defmodule ASDF.Array do
  @moduledoc """
  A view of an ndarray.

  `source` is `:inline`, `{:block, index}`, or `{:external, uri}`. External
  URIs are not opened. Block bytes are read by `to_list/2` or `stream/2`,
  not by `ASDF.tree/1`.

  Uncompressed contiguous data is `pread` from the computed range. There is
  no mmap. A sub-binary of that `pread` shares the bytes that were read, and
  nothing else from the file. zlib blocks are inflated once, capped at the
  header's `data_size`, which was already rejected if it exceeded the limit.

  `float32` and `float16` stay bit containers unless `to_list/2` is called
  with `widen: true`.
  """

  alias ASDF.Block
  alias ASDF.Complex
  alias ASDF.Error
  alias ASDF.Float16
  alias ASDF.Float32
  alias ASDF.Source

  defstruct [
    :datatype,
    :shape,
    :byteorder,
    :source,
    :offset,
    :strides,
    :inline,
    :block,
    :io
  ]

  @typedoc """
  A view of one ndarray. The payload is not copied into the struct.

    * `:datatype` — a parsed descriptor from `parse_datatype/1`, or `:inferred` for a YAML list
    * `:shape` — one non-negative integer per axis
    * `:byteorder` — `:big`, `:little`, or `:not_applicable` for inline YAML values
    * `:source` — `:inline`, `{:block, index}`, or `{:external, uri}`
    * `:offset` — element offset into the payload
    * `:strides` — element strides, or `nil` when the layout is contiguous C order
    * `:inline` — YAML values when `:source` is `:inline`, otherwise `nil`
    * `:block` — the `%ASDF.Block{}` for a block source, otherwise `nil`
    * `:io` — the `%ASDF.Source{}` for a block source
  """
  @type t :: %__MODULE__{
          datatype: term(),
          shape: [non_neg_integer()],
          byteorder: :big | :little | :not_applicable,
          source: :inline | {:block, non_neg_integer()} | {:external, String.t()},
          offset: non_neg_integer(),
          strides: [integer()] | nil,
          inline: term(),
          block: Block.t() | nil,
          io: Source.t()
        }

  @scalars %{
    "int8" => {:int, 8, :signed},
    "int16" => {:int, 16, :signed},
    "int32" => {:int, 32, :signed},
    "int64" => {:int, 64, :signed},
    "uint8" => {:int, 8, :unsigned},
    "uint16" => {:int, 16, :unsigned},
    "uint32" => {:int, 32, :unsigned},
    "uint64" => {:int, 64, :unsigned},
    "float16" => {:float, 16},
    "float32" => {:float, 32},
    "float64" => {:float, 64},
    "complex64" => {:complex, 64},
    "complex128" => {:complex, 128},
    "bool8" => :bool
  }

  @doc """
  Parses `descriptor` from an ndarray mapping.

  `descriptor` is a core scalar name (`"int8"` through `"int64"`,
  `"uint8"` through `"uint64"`, `"float16"`, `"float32"`, `"float64"`,
  `"complex64"`, `"complex128"`, `"bool8"`), a pair `["ascii", n]` or
  `["ucs4", n]` with `n > 0`, or a list of `%{"name" => name, "datatype" => dtype}`
  field maps.

  Returns `{:ok, descriptor}`. Integers are `{:int, bits, :signed | :unsigned}`,
  floats are `{:float, bits}`, complex values are `{:complex, bits}`, bool is
  `:bool`, strings are `{:ascii, n}` or `{:ucs4, n}`, and a field list is
  `{:struct, [{name, descriptor}]}`. Anything else is
  `{:error, %ASDF.Error{reason: :invalid_ndarray}}`. Does not raise.

  ## Examples

      iex> ASDF.Array.parse_datatype("int32")
      {:ok, {:int, 32, :signed}}

      iex> ASDF.Array.parse_datatype(["ascii", 4])
      {:ok, {:ascii, 4}}

      iex> ASDF.Array.parse_datatype([%{"name" => "x", "datatype" => "int8"}])
      {:ok, {:struct, [{"x", {:int, 8, :signed}}]}}

      iex> {:error, error} = ASDF.Array.parse_datatype("nope")
      ...> error.reason
      :invalid_ndarray
  """
  @spec parse_datatype(term()) :: {:ok, term()} | {:error, Error.t()}
  def parse_datatype(name) when is_map_key(@scalars, name), do: {:ok, Map.fetch!(@scalars, name)}

  def parse_datatype(["ascii", n]) when is_integer(n) and n > 0, do: {:ok, {:ascii, n}}
  def parse_datatype(["ucs4", n]) when is_integer(n) and n > 0, do: {:ok, {:ucs4, n}}

  def parse_datatype(fields) when is_list(fields) do
    parse_fields(fields, [])
  end

  def parse_datatype(_other) do
    Error.wrap(
      reason: :invalid_ndarray,
      message: "ndarray datatype is missing or not a core descriptor"
    )
  end

  @doc """
  Decodes `array` into nested lists.

  `array` is an `%ASDF.Array{}`. `opts` accepts `:widen`, default `false`.
  `widen: true` turns `%ASDF.Float16{}` and `%ASDF.Float32{}` into Elixir
  floats. Infinity and NaN in that widening raise `ASDF.Error`.

  Returns `{:ok, value}`. A scalar array returns the scalar. An external URI
  is `{:error, %ASDF.Error{reason: :external_disabled}}`. A bool byte other
  than 0 or 1 is `reason: :invalid_ndarray`. `ucs4` has no decoder and is
  the same reason. Does not raise for those errors.

  ## Examples

      iex> array = %ASDF.Array{datatype: :inferred, shape: [2], source: :inline, inline: [1, 2]}
      ...> ASDF.Array.to_list(array)
      {:ok, [1, 2]}

      iex> array = %ASDF.Array{datatype: :inferred, shape: [2], source: :inline, inline: [1, 2]}
      ...> ASDF.Array.to_list(array, widen: true)
      {:ok, [1, 2]}

      iex> array = %ASDF.Array{datatype: {:int, 8, :signed}, shape: [1], source: {:external, "a.bin"}}
      ...> {:error, error} = ASDF.Array.to_list(array)
      ...> error.reason
      :external_disabled
  """
  @spec to_list(t(), keyword()) :: {:ok, term()} | {:error, Error.t()}
  def to_list(%__MODULE__{} = array, opts \\ []) when is_list(opts) do
    with {:ok, value} <- decode_all(array) do
      {:ok, maybe_widen(value, Keyword.get(opts, :widen, false))}
    end
  end

  @doc """
  Returns a rectangular slice of `array`.

  `array` is an `%ASDF.Array{}`. `ranges` has one entry per axis that is
  sliced. An integer keeps that index. A `first..last//1` range is inclusive,
  matching `Enum.slice/2`. A step other than 1 is
  `{:error, %ASDF.Error{reason: :unsupported_slice}}`. An index outside the
  axis is `reason: :invalid_ndarray`. An external URI is
  `reason: :external_disabled`. Returns `{:ok, value}`. Does not raise.

  ## Examples

      iex> array = %ASDF.Array{datatype: :inferred, shape: [2, 2], source: :inline, inline: [[1, 2], [3, 4]]}
      ...> ASDF.Array.slice(array, [1])
      {:ok, [3, 4]}

      iex> array = %ASDF.Array{datatype: :inferred, shape: [2, 2], source: :inline, inline: [[1, 2], [3, 4]]}
      ...> ASDF.Array.slice(array, [0..0, 1])
      {:ok, [2]}
  """
  @spec slice(t(), [non_neg_integer() | Range.t()]) :: {:ok, term()} | {:error, Error.t()}
  def slice(%__MODULE__{} = array, ranges) when is_list(ranges) do
    slice_bytes(array, ranges)
  end

  @doc """
  Lazily yields axis-0 slices of `array`.

  `array` is an `%ASDF.Array{}` with at least one axis. Returns a stream.
  `Enum.to_list/1` yields one item per row. A one-axis array yields scalars.
  Uncompressed contiguous rows are each a separate `pread`. A zlib block is
  inflated once when the stream starts. The stream opens its own descriptor
  and closes it on halt.

  An external URI or a scalar shape returns
  `{:error, %ASDF.Error{}}` with `reason: :external_disabled` or
  `reason: :invalid_ndarray`, not a stream. A bad bool byte raises
  `ASDF.Error` while the stream is consumed.

  ## Examples

      iex> array = %ASDF.Array{datatype: :inferred, shape: [2, 2], source: :inline, inline: [[1, 2], [3, 4]]}
      ...> Enum.to_list(ASDF.Array.stream(array))
      [[1, 2], [3, 4]]

      iex> array = %ASDF.Array{datatype: :inferred, shape: [], source: :inline, inline: 1}
      ...> {:error, error} = ASDF.Array.stream(array)
      ...> error.reason
      :invalid_ndarray
  """
  @spec stream(t()) :: Enumerable.t() | {:error, Error.t()}
  def stream(%__MODULE__{source: {:external, uri}}) do
    Error.wrap(reason: :external_disabled, message: "external ndarray #{uri} is not opened")
  end

  def stream(%__MODULE__{shape: [rows | _]} = array) do
    Stream.resource(
      fn -> start_stream(array, rows) end,
      &next_row/1,
      &stop_stream/1
    )
  end

  def stream(%__MODULE__{}) do
    Error.wrap(
      reason: :invalid_ndarray,
      message: "stream/1 needs an array with at least one axis"
    )
  end

  defp parse_fields([], acc), do: {:ok, {:struct, Enum.reverse(acc)}}

  defp parse_fields([%{"name" => name, "datatype" => dtype} | rest], acc) when is_binary(name) do
    case parse_datatype(dtype) do
      {:ok, parsed} -> parse_fields(rest, [{name, parsed} | acc])
      {:error, _} = error -> error
    end
  end

  defp parse_fields(_fields, _acc) do
    Error.wrap(
      reason: :invalid_ndarray,
      message: "structured datatype fields need name and datatype"
    )
  end

  defp decode_all(%__MODULE__{source: :inline, inline: inline}), do: {:ok, inline}

  defp decode_all(%__MODULE__{source: {:external, uri}}) do
    Error.wrap(reason: :external_disabled, message: "external ndarray #{uri} is not opened")
  end

  defp decode_all(%__MODULE__{} = array) do
    with {:ok, item} <- itemsize(array.datatype),
         :ok <- reject_negative_strides(array.strides),
         {:ok, decoder} <- decoder(array.datatype, array.byteorder) do
      if packed?(array, item) do
        decode_packed(array, decoder)
      else
        decode_strided(array, item, decoder)
      end
    end
  end

  defp decode_packed(array, decoder) do
    with {:ok, bytes} <- load_contiguous(array, 0, element_count(array.shape)) do
      case safe_nest(bytes, array.shape, decoder) do
        {:ok, value, _rest} -> {:ok, value}
        {:error, _} = error -> error
      end
    end
  end

  defp decode_strided(array, item, decoder) do
    {start, length} = byte_bounds(array.shape, array.strides, item)

    with {:ok, bytes} <- read_bytes(array, array.offset + start, length) do
      safe_pick(array, bytes, item, decoder)
    end
  end

  defp packed?(array, item) do
    array.strides == nil or array.strides == c_strides(array.shape, item)
  end

  defp byte_bounds(shape, strides, item) do
    if Enum.any?(shape, &(&1 == 0)) do
      {0, 0}
    else
      last =
        shape
        |> Enum.zip(strides)
        |> Enum.reduce(0, fn {dim, stride}, acc -> acc + (dim - 1) * stride end)

      {0, last + item}
    end
  end

  defp pick([], bytes, base, _strides, item, dec) do
    <<_::binary-size(base), chunk::binary-size(item), _::binary>> = bytes
    {value, _rest} = dec.(chunk)
    value
  end

  defp pick([0 | _dims], _bytes, _base, _strides, _item, _dec), do: []

  defp pick([n | dims], bytes, base, [stride | strides], item, dec) do
    Enum.map(0..(n - 1), fn index ->
      pick(dims, bytes, base + index * stride, strides, item, dec)
    end)
  end

  defp slice_bytes(%__MODULE__{source: :inline} = array, ranges) do
    with {:ok, value} <- decode_all(array),
         {:ok, sliced} <- slice_term(value, ranges) do
      {:ok, sliced}
    end
  end

  defp slice_bytes(%__MODULE__{source: {:external, uri}}, _ranges) do
    Error.wrap(reason: :external_disabled, message: "external ndarray #{uri} is not opened")
  end

  defp slice_bytes(%__MODULE__{} = array, ranges) do
    with {:ok, item} <- itemsize(array.datatype),
         :ok <- require_packed(array, item),
         {:ok, offset, count, shape} <- span(array, ranges),
         {:ok, bytes} <- load_contiguous(array, offset, count),
         {:ok, decoder} <- decoder(array.datatype, array.byteorder) do
      if byte_size(bytes) == count * item do
        {value, _rest} = nest(bytes, shape, decoder)
        {:ok, value}
      else
        Error.wrap(
          reason: :truncated_array,
          message: "slice read fewer bytes than the shape requires"
        )
      end
    end
  end

  defp slice_term(value, []), do: {:ok, value}

  defp slice_term(list, [index | rest]) when is_integer(index) and is_list(list) do
    case Enum.fetch(list, index) do
      {:ok, value} -> slice_term(value, rest)
      :error -> Error.wrap(reason: :invalid_ndarray, message: "slice index is outside the array")
    end
  end

  defp slice_term(list, [first..last//1 | rest]) when is_list(list) do
    map_slice(Enum.slice(list, first..last), rest)
  end

  defp slice_term(_value, _ranges) do
    Error.wrap(
      reason: :unsupported_slice,
      message: "slice ranges must be indexes or inclusive ranges"
    )
  end

  defp map_slice(items, []) do
    {:ok, items}
  end

  defp map_slice(items, rest) do
    items
    |> Enum.reduce_while({:ok, []}, fn item, {:ok, acc} ->
      case slice_term(item, rest) do
        {:ok, value} -> {:cont, {:ok, [value | acc]}}
        {:error, _} = error -> {:halt, error}
      end
    end)
    |> case do
      {:ok, acc} -> {:ok, Enum.reverse(acc)}
      error -> error
    end
  end

  defp require_packed(array, item) do
    if packed?(array, item) do
      :ok
    else
      Error.wrap(
        reason: :unsupported_slice,
        message: "slicing a non-contiguous array is not supported; read it with to_list/1"
      )
    end
  end

  defp load_contiguous(%__MODULE__{} = array, element_offset, count) do
    with {:ok, item} <- itemsize(array.datatype),
         :ok <- reject_negative_strides(array.strides),
         {:ok, nbytes} <- nbytes(count, item) do
      read_bytes(array, array.offset + element_offset * item, nbytes)
    end
  end

  defp read_bytes(
         %__MODULE__{block: %{compression: :none, checksum: nil} = block, io: io},
         offset,
         nbytes
       ) do
    if offset + nbytes > block.data_size do
      Error.wrap(reason: :invalid_ndarray, message: "array extents pass the end of the block")
    else
      Source.pread(io, block.payload_offset + offset, nbytes)
    end
  end

  defp read_bytes(%__MODULE__{block: %{compression: :none} = block, io: io}, offset, nbytes) do
    with {:ok, used} <- Block.read_payload(io, block, read_limits(block)) do
      if offset + nbytes > byte_size(used) do
        Error.wrap(reason: :invalid_ndarray, message: "array extents pass the end of the block")
      else
        {:ok, binary_part(used, offset, nbytes)}
      end
    end
  end

  defp read_bytes(%__MODULE__{block: %{compression: :zlib} = block, io: io}, offset, nbytes) do
    with {:ok, raw} <- Block.read_payload(io, block, read_limits(block)) do
      if offset + nbytes > byte_size(raw) do
        Error.wrap(
          reason: :invalid_ndarray,
          message: "array extents pass the end of the inflated block"
        )
      else
        {:ok, binary_part(raw, offset, nbytes)}
      end
    end
  end

  defp span(%__MODULE__{shape: shape} = array, ranges) do
    with {:ok, item} <- itemsize(array.datatype),
         :ok <- same_rank(shape, ranges),
         {:ok, offset, count, new_shape} <- contiguous_span(shape, item, ranges) do
      {:ok, offset, count, new_shape}
    end
  end

  defp same_rank(shape, ranges) when length(shape) == length(ranges), do: :ok

  defp same_rank(_shape, _ranges) do
    Error.wrap(reason: :invalid_ndarray, message: "slice rank does not match the array shape")
  end

  defp contiguous_span(shape, item, ranges) do
    strides = c_strides(shape, item)

    case prefix_and_tail(shape, ranges, strides, 0, []) do
      {:ok, offset, count, new_shape} -> {:ok, div(offset, item), count, new_shape}
      {:error, _} = error -> error
    end
  end

  defp prefix_and_tail([], [], _strides, offset, shape) do
    {:ok, offset, 1, Enum.reverse(shape)}
  end

  defp prefix_and_tail([dim | dims], [index | ranges], [stride | strides], offset, shape)
       when is_integer(index) do
    if index >= 0 and index < dim do
      prefix_and_tail(dims, ranges, strides, offset + index * stride, shape)
    else
      Error.wrap(reason: :invalid_ndarray, message: "slice index is outside the array")
    end
  end

  defp prefix_and_tail(
         [dim | dims],
         [first..last//1 | ranges],
         [stride | _strides],
         offset,
         shape
       ) do
    if first >= 0 and last < dim and first <= last and full_tail?(dims, ranges) do
      length = last - first + 1
      count = length * trailing_count(dims)
      {:ok, offset + first * stride, count, Enum.reverse(shape, [length | dims])}
    else
      Error.wrap(
        reason: :unsupported_slice,
        message: "only step-1 slices that keep a contiguous C-order suffix are supported"
      )
    end
  end

  defp prefix_and_tail(_shape, _ranges, _strides, _offset, _acc) do
    Error.wrap(
      reason: :unsupported_slice,
      message: "slice ranges must be indexes or inclusive ranges"
    )
  end

  defp full_tail?([], []), do: true

  defp full_tail?([dim | dims], [0..last//1 | ranges]) when last == dim - 1,
    do: full_tail?(dims, ranges)

  defp full_tail?(_dims, _ranges), do: false

  defp trailing_count(dims), do: Enum.reduce(dims, 1, &(&1 * &2))

  defp c_strides(shape, itemsize) do
    {rev, _} =
      Enum.reduce(Enum.reverse(shape), {[], itemsize}, fn dim, {acc, stride} ->
        {[stride | acc], stride * dim}
      end)

    rev
  end

  defp reject_negative_strides(nil), do: :ok

  defp reject_negative_strides(strides) do
    if Enum.all?(strides, &(&1 >= 0)) do
      :ok
    else
      Error.wrap(reason: :unsupported_stride, message: "negative strides are not supported")
    end
  end

  defp nbytes(count, item) when count >= 0 and item > 0, do: {:ok, count * item}

  defp nbytes(_count, _item),
    do: Error.wrap(reason: :invalid_ndarray, message: "array size is not positive")

  defp element_count([]), do: 1
  defp element_count(shape), do: Enum.reduce(shape, 1, &(&1 * &2))

  defp itemsize({:int, bits, _}), do: {:ok, div(bits, 8)}
  defp itemsize({:float, 16}), do: {:ok, 2}
  defp itemsize({:float, 32}), do: {:ok, 4}
  defp itemsize({:float, 64}), do: {:ok, 8}
  defp itemsize({:complex, 64}), do: {:ok, 8}
  defp itemsize({:complex, 128}), do: {:ok, 16}
  defp itemsize(:bool), do: {:ok, 1}
  defp itemsize({:ascii, n}), do: {:ok, n}
  defp itemsize({:ucs4, n}), do: {:ok, n * 4}

  defp itemsize({:struct, fields}) do
    Enum.reduce_while(fields, {:ok, 0}, fn {_name, dtype}, {:ok, acc} ->
      case itemsize(dtype) do
        {:ok, n} -> {:cont, {:ok, acc + n}}
        {:error, _} = error -> {:halt, error}
      end
    end)
  end

  defp itemsize(:inferred),
    do: Error.wrap(reason: :invalid_ndarray, message: "inline array has no binary layout")

  defp decoder({:int, bits, signed}, order) do
    bytes = div(bits, 8)

    {:ok,
     fn <<chunk::binary-size(bytes), rest::binary>> ->
       {read_int(chunk, bits, signed, order), rest}
     end}
  end

  defp decoder({:float, 64}, order) do
    {:ok,
     fn <<chunk::binary-size(8), rest::binary>> ->
       {read_f64(chunk, order), rest}
     end}
  end

  defp decoder({:float, 32}, order) do
    {:ok,
     fn <<chunk::binary-size(4), rest::binary>> ->
       {read_f32(chunk, order), rest}
     end}
  end

  defp decoder({:float, 16}, order) do
    {:ok,
     fn <<chunk::binary-size(2), rest::binary>> ->
       {read_f16(chunk, order), rest}
     end}
  end

  defp decoder({:complex, 64}, order) do
    {:ok, fn bin -> read_complex(bin, 4, order, &read_f32/2) end}
  end

  defp decoder({:complex, 128}, order) do
    {:ok, fn bin -> read_complex(bin, 8, order, &read_f64/2) end}
  end

  defp decoder(:bool, _order) do
    {:ok,
     fn
       <<0, rest::binary>> -> {false, rest}
       <<1, rest::binary>> -> {true, rest}
       <<_other, _rest::binary>> -> throw(:bad_bool)
     end}
  end

  defp decoder({:ascii, n}, _order) do
    {:ok,
     fn <<chunk::binary-size(n), rest::binary>> ->
       {chunk, rest}
     end}
  end

  defp decoder({:struct, fields}, order) do
    {:ok,
     fn bin ->
       Enum.reduce(fields, {%{}, bin}, fn {name, dtype}, {acc, rest} ->
         {:ok, dec} = decoder(dtype, order)
         {value, rest} = dec.(rest)
         {Map.put(acc, name, value), rest}
       end)
     end}
  end

  defp decoder(_dtype, _order),
    do: Error.wrap(reason: :invalid_ndarray, message: "no decoder for this datatype")

  defp read_complex(bin, width, order, reader) do
    <<real::binary-size(width), imag::binary-size(width), rest::binary>> = bin
    {%Complex{real: reader.(real, order), imag: reader.(imag, order)}, rest}
  end

  defp read_int(chunk, bits, :signed, :little) do
    <<value::signed-little-integer-size(bits)>> = chunk
    value
  end

  defp read_int(chunk, bits, :signed, :big) do
    <<value::signed-big-integer-size(bits)>> = chunk
    value
  end

  defp read_int(chunk, bits, :unsigned, :little) do
    <<value::unsigned-little-integer-size(bits)>> = chunk
    value
  end

  defp read_int(chunk, bits, :unsigned, :big) do
    <<value::unsigned-big-integer-size(bits)>> = chunk
    value
  end

  defp read_f64(<<value::float-little-64>>, :little), do: value
  defp read_f64(<<value::float-big-64>>, :big), do: value
  defp read_f32(<<bits::unsigned-little-32>>, :little), do: %Float32{bits: bits}
  defp read_f32(<<bits::unsigned-big-32>>, :big), do: %Float32{bits: bits}
  defp read_f16(<<bits::unsigned-little-16>>, :little), do: %Float16{bits: bits}
  defp read_f16(<<bits::unsigned-big-16>>, :big), do: %Float16{bits: bits}

  defp safe_nest(bin, shape, decoder) do
    {value, rest} = nest(bin, shape, decoder)
    {:ok, value, rest}
  catch
    :throw, :bad_bool -> bool_error()
  end

  defp safe_pick(array, bytes, item, decoder) do
    {:ok, pick(array.shape, bytes, 0, array.strides, item, decoder)}
  catch
    :throw, :bad_bool -> bool_error()
  end

  defp bool_error do
    Error.wrap(reason: :invalid_ndarray, message: "bool8 value is not 0 or 1")
  end

  defp nest(bin, [], dec), do: dec.(bin)

  defp nest(bin, [0 | _rest], _dec), do: {[], bin}

  defp nest(bin, [n], dec) when is_integer(n) and n > 0 do
    Enum.reduce(1..n, {[], bin}, fn _, {acc, rest} ->
      {value, rest} = dec.(rest)
      {[value | acc], rest}
    end)
    |> then(fn {acc, rest} -> {Enum.reverse(acc), rest} end)
  end

  defp nest(bin, [n | inner], dec) do
    Enum.reduce(1..n, {[], bin}, fn _, {acc, rest} ->
      {value, rest} = nest(rest, inner, dec)
      {[value | acc], rest}
    end)
    |> then(fn {acc, rest} -> {Enum.reverse(acc), rest} end)
  end

  defp maybe_widen(value, false), do: value
  defp maybe_widen(%Float32{} = value, true), do: Float32.to_float(value)
  defp maybe_widen(%Float16{} = value, true), do: Float16.to_float(value)

  defp maybe_widen(%Complex{real: real, imag: imag}, true) do
    %Complex{real: maybe_widen(real, true), imag: maybe_widen(imag, true)}
  end

  defp maybe_widen(list, true) when is_list(list), do: Enum.map(list, &maybe_widen(&1, true))

  defp maybe_widen(map, true) when is_map(map),
    do: Map.new(map, fn {k, v} -> {k, maybe_widen(v, true)} end)

  defp maybe_widen(other, true), do: other

  defp start_stream(%__MODULE__{source: :inline, inline: data}, rows) when is_list(data) do
    {:inline, data, 0, rows}
  end

  defp start_stream(%__MODULE__{source: {:external, uri}}, _rows) do
    {:error,
     %Error{
       format: :asdf,
       reason: :external_disabled,
       message: "external ndarray #{uri} is not opened"
     }}
  end

  defp start_stream(array, rows) do
    case Source.reopen(array.io) do
      {:ok, io} ->
        case stream_cache(io, array) do
          {:ok, cache} -> {io, array, 0, rows, cache}
          {:error, error} -> Source.close(io) && {:error, error}
        end

      {:error, error} ->
        {:error, error}
    end
  end

  defp stream_cache(io, %{block: %{compression: :zlib}} = array) do
    case inflate_for_stream(%{array | io: io}) do
      raw when is_binary(raw) -> {:ok, raw}
      {:error, error} -> {:error, error}
    end
  end

  defp stream_cache(io, %{block: %{checksum: checksum} = block}) when checksum != nil do
    case Block.read_payload(io, block, read_limits(block)) do
      {:ok, _used} -> {:ok, :row}
      {:error, error} -> {:error, error}
    end
  end

  defp stream_cache(_io, _array), do: {:ok, :row}

  defp read_limits(block) do
    %ASDF.Limits{max_block_bytes: max(block.data_size, block.used_size)}
  end

  defp inflate_for_stream(array) do
    case Block.read_payload(array.io, array.block, read_limits(array.block)) do
      {:ok, raw} -> raw
      {:error, %Error{} = error} -> {:error, error}
    end
  end

  defp next_row({:inline, _data, row, rows}) when row >= rows, do: {:halt, :done}

  defp next_row({:inline, data, row, rows}) do
    {[Enum.at(data, row)], {:inline, data, row + 1, rows}}
  end

  defp next_row({:error, %Error{} = error}) do
    raise error
  end

  defp next_row({_io, _array, row, rows, _cache}) when row >= rows, do: {:halt, :done}

  defp next_row({io, array, row, rows, cache}) do
    case row_bytes(io, array, row, cache) do
      {:ok, bytes} ->
        decode_stream_row(io, array, row, rows, cache, bytes)

      {:error, %Error{} = error} ->
        Source.close(io)
        raise error
    end
  end

  defp decode_stream_row(io, array, row, rows, cache, bytes) do
    {:ok, decoder} = decoder(array.datatype, array.byteorder)
    inner = if length(array.shape) == 1, do: [], else: tl(array.shape)

    case safe_nest(bytes, inner, decoder) do
      {:ok, value, _rest} ->
        {[value], {io, array, row + 1, rows, cache}}

      {:error, %Error{} = error} ->
        Source.close(io)
        raise error
    end
  end

  defp row_bytes(_io, _array, _row, {:error, error}), do: {:error, error}

  defp row_bytes(io, %{block: %{compression: :none}} = array, row, :row) do
    {:ok, item} = itemsize(array.datatype)
    row_items = if length(array.shape) == 1, do: 1, else: element_count(tl(array.shape))
    nbytes = row_items * item
    offset = array.offset + row * nbytes
    Source.pread(io, array.block.payload_offset + offset, nbytes)
  end

  defp row_bytes(_io, array, row, raw) when is_binary(raw) do
    {:ok, item} = itemsize(array.datatype)
    row_items = if length(array.shape) == 1, do: 1, else: element_count(tl(array.shape))
    nbytes = row_items * item
    offset = array.offset + row * nbytes
    {:ok, binary_part(raw, offset, nbytes)}
  end

  defp stop_stream(:done), do: :ok
  defp stop_stream({:inline, _data, _row, _rows}), do: :ok
  defp stop_stream({:error, _error}), do: :ok
  defp stop_stream({io, _array, _row, _rows, _cache}), do: Source.close(io)

  # `stream/1` on a scalar-shaped array returns an error tuple, not a stream.
  # The clause above covers rank >= 1. Rank 0 is rejected by the head that
  # does not match `[rows | _]`.
end
