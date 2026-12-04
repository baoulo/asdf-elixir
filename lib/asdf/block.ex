defmodule ASDF.Block do
  @moduledoc """
  One binary block header.

  The payload is not stored here. `payload_offset` and the sizes are enough
  to `pread` it later. `checksum` is nil when the header's 16 bytes are
  zeros, which the spec defines as "do not check".
  """

  alias ASDF.Error
  alias ASDF.Limits
  alias ASDF.Source
  alias ASDF.Warning
  alias ASDF.YAML

  defstruct [
    :index,
    :header_offset,
    :header_size,
    :flags,
    :compression,
    :allocated_size,
    :used_size,
    :data_size,
    :checksum,
    :payload_offset,
    :streamed
  ]

  @typedoc """
  Compression stored in the 4-byte field. `:none` is four zero bytes.
  `:zlib` is the ASCII bytes `zlib`. `bzp2` is rejected and is not a value
  of this type.
  """
  @type compression :: :none | :zlib

  @typedoc """
  One block header. The payload is not stored.

    * `:index` — zero-based position in the file
    * `:header_offset` — byte offset of the magic
    * `:header_size` — size of the header body after the 2-byte length
    * `:flags` — raw flag word; bit 0 means streamed
    * `:compression` — `:none` or `:zlib`
    * `:allocated_size` — bytes reserved for the stored payload
    * `:used_size` — stored bytes that are meaningful
    * `:data_size` — size after decompression; equals `:used_size` when uncompressed
    * `:checksum` — 16-byte MD5 of the used bytes, or `nil` when the field is zeros
    * `:payload_offset` — first byte of the stored payload
    * `:streamed` — `true` when the header is the last block and the file has no index
  """
  @type t :: %__MODULE__{
          index: non_neg_integer(),
          header_offset: non_neg_integer(),
          header_size: non_neg_integer(),
          flags: non_neg_integer(),
          compression: compression(),
          allocated_size: non_neg_integer(),
          used_size: non_neg_integer(),
          data_size: non_neg_integer(),
          checksum: binary() | nil,
          payload_offset: non_neg_integer(),
          streamed: boolean()
        }

  @magic <<0xD3, "BLK">>
  @index_unix "#ASDF BLOCK INDEX\n"
  @index_dos "#ASDF BLOCK INDEX\r\n"
  @chunk 65_536

  @doc """
  Encodes one block header.

  `opts` is a keyword list.

    * `:used_size` — required non-negative integer, the stored payload size
    * `:allocated_size` — optional, defaults to `:used_size`
    * `:data_size` — optional, defaults to `:used_size`
    * `:compression` — `:none` (default) or `:zlib`
    * `:streamed` — `false` (default) or `true`, which sets flag bit 0
    * `:checksum` — `:skip` (default) writes 16 zero bytes; a 16-byte binary
      is stored as the checksum

  Returns a binary. The first four bytes are `<<0xD3, "BLK">>`, then a
  16-bit big-endian body size of 48, then the 48-byte body. This function
  does not compress the payload and does not raise for a known option.
  An unknown `:compression` raises `FunctionClauseError`.

  ## Examples

      iex> <<0xD3, "BLK", size::unsigned-big-16, rest::binary>> = ASDF.Block.encode(used_size: 4)
      ...> {size, byte_size(rest)}
      {48, 48}

      iex> ASDF.Block.encode(used_size: 0, compression: :zlib) |> binary_part(10, 4)
      "zlib"
  """
  @spec encode(keyword()) :: binary()
  def encode(opts) when is_list(opts) do
    streamed = Keyword.get(opts, :streamed, false)
    compression = Keyword.get(opts, :compression, :none)
    used = Keyword.fetch!(opts, :used_size)
    allocated = Keyword.get(opts, :allocated_size, used)
    data_size = Keyword.get(opts, :data_size, used)
    checksum = checksum_bytes(Keyword.get(opts, :checksum, :skip))
    flags = if streamed, do: 1, else: 0

    body = <<
      flags::unsigned-big-32,
      compression_bytes(compression)::binary-size(4),
      allocated::unsigned-big-64,
      used::unsigned-big-64,
      data_size::unsigned-big-64,
      checksum::binary-size(16)
    >>

    <<@magic::binary, byte_size(body)::unsigned-big-16, body::binary>>
  end

  @doc """
  Scans block headers starting at `offset`.

  `source` is an `%ASDF.Source{}`. `offset` is the first byte after the tree.
  `limits` is an `%ASDF.Limits{}`. `mode` is `:strict` or `:permissive`.

  Returns `{:ok, blocks, warnings}`. An empty range returns `{:ok, [], []}`.
  The optional `#ASDF BLOCK INDEX` is checked against the scanned offsets.
  A mismatch is `{:error, %ASDF.Error{reason: :invalid_block_index}}` in
  `:strict` mode. In `:permissive` mode the scan is kept and a warning is
  recorded. `bzp2` is `reason: :unsupported_compression`. A header that
  claims more bytes than `max_block_bytes` is `reason: :decompression_bomb`.
  Does not read payloads and does not raise.

  ## Examples

      iex> header = ASDF.Block.encode(used_size: 0)
      ...> {:ok, source} = ASDF.Source.open({:binary, header})
      ...> {:ok, [block], warnings} = ASDF.Block.scan(source, 0, ASDF.Limits.default(), :strict)
      ...> ASDF.Source.close(source)
      ...> {block.compression, block.used_size, warnings}
      {:none, 0, []}
  """
  @spec scan(Source.t(), non_neg_integer(), Limits.t(), :strict | :permissive) ::
          {:ok, [t()], [Warning.t()]} | {:error, Error.t()}
  def scan(source, offset, limits, mode) do
    with {:ok, blocks} <- read_blocks(source, offset, limits, []),
         {:ok, warnings} <- check_index(source, blocks, limits, mode) do
      {:ok, blocks, warnings}
    end
  end

  @doc """
  Reads and checks the used payload of `block`.

  `source` is an `%ASDF.Source{}`. `block` is an `%ASDF.Block{}` from `scan/4`.
  `limits` is an `%ASDF.Limits{}`. Returns `{:ok, bytes}`. Uncompressed bytes
  are the used payload. `:zlib` bytes are inflated, and the result is capped
  by `data_size`.

  A checksum that does not match is `reason: :checksum_mismatch`. A stored
  or inflated size above `max_block_bytes` is `reason: :decompression_bomb`.
  A short read is `reason: :truncated_block`. Does not raise.

  ## Examples

      iex> header = ASDF.Block.encode(used_size: 0)
      ...> {:ok, source} = ASDF.Source.open({:binary, header})
      ...> {:ok, [block], _warnings} = ASDF.Block.scan(source, 0, ASDF.Limits.default(), :strict)
      ...> {:ok, payload} = ASDF.Block.read_payload(source, block, ASDF.Limits.default())
      ...> ASDF.Source.close(source)
      ...> payload
      ""
  """
  @spec read_payload(Source.t(), t(), Limits.t()) :: {:ok, binary()} | {:error, Error.t()}
  def read_payload(source, %__MODULE__{} = block, limits) do
    with :ok <- size_cap(block, limits),
         {:ok, used} <- Source.pread(source, block.payload_offset, block.used_size),
         :ok <- complete_read(used, block),
         :ok <- verify_checksum(used, block),
         {:ok, raw} <- decode_compression(used, block, limits) do
      {:ok, raw}
    end
  end

  defp checksum_bytes(:skip), do: <<0::128>>
  defp checksum_bytes(bin) when is_binary(bin) and byte_size(bin) == 16, do: bin

  defp compression_bytes(:none), do: <<0, 0, 0, 0>>
  defp compression_bytes(:zlib), do: "zlib"

  defp read_blocks(source, offset, limits, acc) do
    if length(acc) > limits.max_blocks do
      Error.wrap(
        reason: :too_many_blocks,
        offset: offset,
        message: "more than #{limits.max_blocks} blocks"
      )
    else
      read_next(source, offset, limits, acc)
    end
  end

  defp read_next(source, offset, _limits, acc) when offset >= source.size do
    {:ok, Enum.reverse(acc)}
  end

  defp read_next(source, offset, limits, acc) do
    case locate(source, offset, acc) do
      :eof ->
        {:ok, Enum.reverse(acc)}

      {:padding, magic_at} ->
        parse_and_continue(source, magic_at, limits, acc)

      {:exact, magic_at} ->
        parse_and_continue(source, magic_at, limits, acc)

      {:index, at} ->
        if acc == [] do
          Error.wrap(
            reason: :invalid_block_index,
            offset: at,
            source: Source.label(source),
            message: "block index is present but the file has no blocks"
          )
        else
          {:ok, Enum.reverse(acc)}
        end

      {:error, %Error{}} = error ->
        error
    end
  end

  defp parse_and_continue(source, magic_at, limits, acc) do
    with {:ok, block} <- parse_header(source, magic_at, length(acc), limits) do
      next = if block.streamed, do: source.size, else: block.payload_offset + block.allocated_size
      read_blocks(source, next, limits, [block | acc])
    end
  end

  defp locate(source, offset, []) do
    case search_marker(source, offset) do
      :none -> :eof
      {:ok, at, :magic} -> {:padding, at}
      {:ok, at, :index} -> {:index, at}
    end
  end

  defp locate(source, offset, _acc) do
    with {:ok, peek} <- Source.pread(source, offset, min(24, max(source.size - offset, 0))) do
      cond do
        peek == <<>> ->
          :eof

        zeros_only?(peek) and rest_is_padding?(source, offset) ->
          :eof

        match?(@index_unix <> _, peek) or match?(@index_dos <> _, peek) ->
          {:index, offset}

        match?(@magic <> _, peek) ->
          {:exact, offset}

        true ->
          Error.wrap(
            reason: :invalid_block,
            offset: offset,
            source: Source.label(source),
            message: "expected a block header or the block index after the previous block"
          )
      end
    end
  end

  defp rest_is_padding?(source, offset) when offset >= source.size, do: true

  defp rest_is_padding?(source, offset) do
    want = min(65_536, source.size - offset)

    case Source.pread(source, offset, want) do
      {:ok, chunk} ->
        zeros_only?(chunk) and rest_is_padding?(source, offset + byte_size(chunk))

      _ ->
        false
    end
  end

  defp zeros_only?(bin), do: :binary.replace(bin, <<0>>, <<>>, [:global]) == <<>>

  defp search_marker(source, offset), do: search_marker(source, offset, <<>>)

  defp search_marker(source, offset, carry) when offset >= source.size do
    match_at(carry, offset - byte_size(carry))
  end

  defp search_marker(source, offset, carry) do
    want = min(@chunk, source.size - offset)

    with {:ok, chunk} <- Source.pread(source, offset, want) do
      window = carry <> chunk

      case match_at(window, offset - byte_size(carry)) do
        :none ->
          keep = min(24, byte_size(window))

          search_marker(
            source,
            offset + byte_size(chunk),
            binary_part(window, byte_size(window) - keep, keep)
          )

        found ->
          found
      end
    end
  end

  defp match_at(<<>>, _base), do: :none

  defp match_at(window, base) do
    magic = :binary.match(window, @magic)
    index = :binary.match(window, [@index_unix, @index_dos])

    case earliest(magic, index) do
      :none -> :none
      {:magic, pos} -> {:ok, base + pos, :magic}
      {:index, pos} -> {:ok, base + pos, :index}
    end
  end

  defp earliest(:nomatch, :nomatch), do: :none
  defp earliest({pos, _}, :nomatch), do: {:magic, pos}
  defp earliest(:nomatch, {pos, _}), do: {:index, pos}
  defp earliest({m, _}, {i, _}) when m <= i, do: {:magic, m}
  defp earliest(_, {i, _}), do: {:index, i}

  defp parse_header(source, offset, index, limits) do
    with {:ok, prefix} <- Source.pread(source, offset, 6),
         {:ok, header_size} <- header_size(prefix, offset, source),
         {:ok, body} <- Source.pread(source, offset + 6, header_size),
         :ok <- complete_header(body, header_size, offset, source) do
      decode_body(body, header_size, offset, index, source, limits)
    end
  end

  defp header_size(@magic <> <<size::unsigned-big-16>>, _offset, _source), do: {:ok, size}

  defp header_size(bin, offset, source) when byte_size(bin) < 6 do
    Error.wrap(
      reason: :truncated_block,
      offset: offset,
      source: Source.label(source),
      message: "block header is truncated"
    )
  end

  defp header_size(_bin, offset, source) do
    Error.wrap(
      reason: :invalid_block,
      offset: offset,
      source: Source.label(source),
      message: "block magic is missing"
    )
  end

  defp complete_header(body, header_size, offset, source) do
    if byte_size(body) == header_size do
      :ok
    else
      Error.wrap(
        reason: :truncated_block,
        offset: offset,
        source: Source.label(source),
        message: "block header_size asks for bytes the file does not contain"
      )
    end
  end

  defp decode_body(_body, header_size, offset, _index, source, _limits) when header_size < 32 do
    Error.wrap(
      reason: :invalid_block,
      offset: offset,
      source: Source.label(source),
      message: "block header_size #{header_size} is smaller than the 1.0.0 fields"
    )
  end

  defp decode_body(body, header_size, offset, index, source, limits) do
    <<flags::unsigned-big-32, comp::binary-size(4), allocated::unsigned-big-64,
      used::unsigned-big-64, data_size::unsigned-big-64, rest::binary>> = body

    checksum = checksum_field(rest)
    streamed = Bitwise.band(flags, 1) == 1
    payload_offset = offset + 6 + header_size

    with {:ok, compression} <- compression_name(comp, offset, source),
         :ok <-
           field_bounds(
             streamed,
             allocated,
             used,
             data_size,
             compression,
             payload_offset,
             source,
             limits
           ) do
      {:ok,
       %__MODULE__{
         index: index,
         header_offset: offset,
         header_size: header_size,
         flags: flags,
         compression: compression,
         allocated_size: if(streamed, do: 0, else: allocated),
         used_size: if(streamed, do: source.size - payload_offset, else: used),
         data_size: data_size,
         checksum: checksum,
         payload_offset: payload_offset,
         streamed: streamed
       }}
    end
  end

  defp checksum_field(<<bytes::binary-size(16), _::binary>>) when bytes == <<0::128>>, do: nil
  defp checksum_field(<<bytes::binary-size(16), _::binary>>), do: bytes
  defp checksum_field(_rest), do: nil

  defp compression_name(<<0, 0, 0, 0>>, _offset, _source), do: {:ok, :none}
  defp compression_name("zlib", _offset, _source), do: {:ok, :zlib}

  defp compression_name("bzp2", offset, source) do
    Error.wrap(
      reason: :unsupported_compression,
      offset: offset,
      source: Source.label(source),
      message: "bzp2 block compression is not implemented"
    )
  end

  defp compression_name(other, offset, source) do
    Error.wrap(
      reason: :unknown_compression,
      offset: offset,
      source: Source.label(source),
      message: "unknown block compression #{inspect(other)}"
    )
  end

  defp field_bounds(
         true,
         _allocated,
         _used,
         data_size,
         _compression,
         payload_offset,
         source,
         limits
       ) do
    cond do
      payload_offset > source.size ->
        Error.wrap(
          reason: :truncated_block,
          offset: payload_offset,
          message: "streamed block starts past EOF"
        )

      source.size - payload_offset > limits.max_block_bytes ->
        Error.wrap(
          reason: :decompression_bomb,
          offset: payload_offset,
          message: "streamed block is larger than #{limits.max_block_bytes} bytes"
        )

      data_size > limits.max_block_bytes ->
        Error.wrap(
          reason: :decompression_bomb,
          offset: payload_offset,
          message: "streamed block data_size exceeds #{limits.max_block_bytes}"
        )

      true ->
        :ok
    end
  end

  defp field_bounds(
         false,
         allocated,
         used,
         data_size,
         compression,
         payload_offset,
         source,
         limits
       ) do
    end_offset = payload_offset + allocated

    cond do
      used > allocated ->
        Error.wrap(
          reason: :invalid_block,
          offset: payload_offset,
          message: "used_size is larger than allocated_size"
        )

      compression == :none and data_size != used ->
        Error.wrap(
          reason: :invalid_block,
          offset: payload_offset,
          message: "uncompressed data_size must equal used_size"
        )

      used > limits.max_block_bytes or data_size > limits.max_block_bytes ->
        Error.wrap(
          reason: :decompression_bomb,
          offset: payload_offset,
          message: "block size exceeds #{limits.max_block_bytes} before the payload is read"
        )

      end_offset < payload_offset ->
        Error.wrap(
          reason: :invalid_block,
          offset: payload_offset,
          message: "block size overflowed"
        )

      end_offset > source.size ->
        Error.wrap(
          reason: :truncated_block,
          offset: payload_offset,
          message: "block extends past the end of the file"
        )

      true ->
        :ok
    end
  end

  defp check_index(source, blocks, limits, mode) do
    case index_offset(source, blocks) do
      :absent ->
        {:ok, []}

      {:present, at} ->
        validate_index(source, blocks, at, limits, mode)

      {:error, %Error{}} = error ->
        error
    end
  end

  defp index_offset(_source, [%{streamed: true} | _]), do: :absent

  # The forward scan already walked every byte after the tree. An empty
  # block list means that walk found neither a magic nor an index, so there
  # is nothing left to check. Searching from byte 0 would re-read the file
  # and could mistake the same text inside the YAML tree for an index.
  defp index_offset(_source, []), do: :absent

  defp index_offset(source, blocks) do
    at = end_of(List.last(blocks))

    if at < source.size do
      {:ok, peek} = Source.pread(source, at, min(20, source.size - at))

      cond do
        match?(@index_unix <> _, peek) or match?(@index_dos <> _, peek) ->
          {:present, at}

        zeros_only?(peek) and rest_is_padding?(source, at) ->
          :absent

        true ->
          Error.wrap(
            reason: :invalid_block,
            offset: at,
            message: "bytes after the last block are not a block index"
          )
      end
    else
      :absent
    end
  end

  defp end_of(%{streamed: true, payload_offset: payload, used_size: used}), do: payload + used
  defp end_of(%{payload_offset: payload, allocated_size: allocated}), do: payload + allocated

  defp validate_index(source, blocks, at, limits, mode) do
    with {:ok, text} <- read_index_text(source, at, limits),
         {:ok, offsets, _warnings} <- YAML.parse(text, limits: limits, mode: :strict),
         :ok <- offsets_match(offsets, blocks, at) do
      {:ok, []}
    else
      {:error, %Error{} = error} ->
        if mode == :permissive do
          {:ok, [%Warning{reason: :invalid_block_index, offset: at, message: error.message}]}
        else
          {:error, %{error | reason: :invalid_block_index, offset: error.offset || at}}
        end
    end
  end

  defp read_index_text(source, at, limits) do
    length = min(limits.max_tree_bytes, source.size - at)

    with {:ok, bin} <- Source.pread(source, at, length) do
      case strip_index_header(bin) do
        {:ok, yaml} ->
          {:ok, yaml}

        :error ->
          Error.wrap(
            reason: :invalid_block_index,
            offset: at,
            message: "block index header is not followed by YAML"
          )
      end
    end
  end

  defp strip_index_header(@index_unix <> rest), do: take_yaml(rest)
  defp strip_index_header(@index_dos <> rest), do: take_yaml(rest)
  defp strip_index_header(_bin), do: :error

  defp take_yaml(rest) do
    case :binary.match(rest, ["\n...\n", "\n...\r\n", "\r\n...\r\n", "\r\n...\n"]) do
      {pos, len} ->
        {:ok, binary_part(rest, 0, pos + len)}

      :nomatch ->
        if ends_with_document?(rest), do: {:ok, rest}, else: :error
    end
  end

  defp ends_with_document?("..."), do: true

  defp ends_with_document?(rest) when byte_size(rest) >= 4 do
    binary_part(rest, byte_size(rest) - 4, 4) == "\n..."
  end

  defp ends_with_document?(_rest), do: false

  defp offsets_match(offsets, blocks, index_at) when is_list(offsets) do
    expected = Enum.map(blocks, & &1.header_offset)

    cond do
      offsets != expected ->
        Error.wrap(
          reason: :invalid_block_index,
          offset: index_at,
          message: "block index offsets do not match the block headers"
        )

      not monotonic?(offsets) ->
        Error.wrap(
          reason: :invalid_block_index,
          offset: index_at,
          message: "block index offsets are not increasing"
        )

      true ->
        :ok
    end
  end

  defp offsets_match(_offsets, _blocks, index_at) do
    Error.wrap(
      reason: :invalid_block_index,
      offset: index_at,
      message: "block index YAML is not a list of offsets"
    )
  end

  defp monotonic?(offsets) do
    offsets
    |> Enum.chunk_every(2, 1, :discard)
    |> Enum.all?(fn [a, b] -> is_integer(a) and is_integer(b) and b > a end)
  end

  defp size_cap(%{data_size: data_size, used_size: used}, limits) do
    if data_size > limits.max_block_bytes or used > limits.max_block_bytes do
      Error.wrap(
        reason: :decompression_bomb,
        message: "refusing to read a block larger than #{limits.max_block_bytes} bytes"
      )
    else
      :ok
    end
  end

  defp complete_read(used, block) do
    if byte_size(used) == block.used_size do
      :ok
    else
      Error.wrap(
        reason: :truncated_block,
        offset: block.payload_offset,
        message: "block payload is shorter than used_size"
      )
    end
  end

  defp verify_checksum(_used, %{checksum: nil}), do: :ok

  defp verify_checksum(used, %{checksum: expected, payload_offset: offset}) do
    actual = :crypto.hash(:md5, used)

    if actual == expected do
      :ok
    else
      Error.wrap(
        reason: :checksum_mismatch,
        offset: offset,
        message: "block MD5 does not match the header"
      )
    end
  end

  defp decode_compression(used, %{compression: :none, data_size: data_size}, _limits) do
    if byte_size(used) == data_size do
      {:ok, used}
    else
      Error.wrap(
        reason: :invalid_block,
        message: "uncompressed payload length does not match data_size"
      )
    end
  end

  defp decode_compression(used, %{compression: :zlib, data_size: data_size}, limits) do
    if data_size > limits.max_block_bytes do
      Error.wrap(
        reason: :decompression_bomb,
        message: "zlib data_size exceeds the block byte limit"
      )
    else
      inflate(used, data_size)
    end
  end

  defp inflate(used, expected) do
    z = :zlib.open()

    try do
      :zlib.inflateInit(z)
      data = used |> then(&:zlib.inflate(z, &1)) |> IO.iodata_to_binary()
      :zlib.inflateEnd(z)

      if byte_size(data) == expected do
        {:ok, data}
      else
        Error.wrap(
          reason: :invalid_block,
          message: "zlib output is #{byte_size(data)} bytes, header data_size is #{expected}"
        )
      end
    catch
      :error, _ ->
        Error.wrap(reason: :invalid_block, message: "zlib block did not inflate")
    after
      :zlib.close(z)
    end
  end
end
