defmodule ASDF.Writer do
  @moduledoc """
  Writes one ASDF 1.0.0 file.

  The tree is YAML 1.1 with `%TAG ! tag:stsci.edu:asdf/`. Core tags under
  `tag:stsci.edu:asdf/` are written with the `!` handle. Any other tag is
  written as `!<uri>` so the text survives a round trip.

  Mapping keys are sorted. That keeps the file stable. Block payloads are
  contiguous and C-ordered. `byteorder` is the array's own order. A zlib
  block is written only when `compression: :zlib` is passed. Streamed
  blocks are not written.

  An external ndarray URI is written only when `allow_external: true` and
  `external_root` is set. The path must be relative, must not contain a
  `..` segment, and must stay under that root. The file is not opened.
  """

  alias ASDF.Array
  alias ASDF.Block
  alias ASDF.Error
  alias ASDF.Float16
  alias ASDF.Float32
  alias ASDF.Sink
  alias ASDF.Tagged
  alias ASDF.YAML.Scalar

  @core "tag:stsci.edu:asdf/"
  @asdf_root @core <> "core/asdf-1.1.0"

  @doc """
  Writes `tree` to `sink`.

  `sink` is a filesystem path or `:binary`. `tree` is a map, a list, a
  scalar, an `%ASDF.Tagged{}`, an `%ASDF.Array{}`, an `%ASDF.Float32{}`, or
  an `%ASDF.Float16{}`. A bare map is wrapped as
  `tag:stsci.edu:asdf/core/asdf-1.1.0`. `opts`:

    * `:compression` — `:none` (default) or `:zlib`
    * `:allow_external` — `false` (default). `true` allows an external URI
    * `:external_root` — required directory when `:allow_external` is `true`

  A path returns `:ok`. `:binary` returns `{:ok, bytes}`. Mapping keys that
  are not strings are `reason: :invalid_key`. An external URI without both
  options is `reason: :external_disabled`. A path that escapes
  `:external_root` is `reason: :external_path`. A term the writer cannot
  encode is `reason: :unsupported_write`. A path that cannot be written is
  `reason: :io`. Does not raise.

  ## Examples

      iex> {:ok, bytes} = ASDF.Writer.write(:binary, %{"hello" => "world"})
      ...> String.contains?(bytes, "%YAML 1.1")
      true

      iex> {:error, error} = ASDF.Writer.write(:binary, %{count: 1})
      ...> error.reason
      :invalid_key
  """
  @spec write(Path.t() | :binary, term(), keyword()) ::
          :ok | {:ok, binary()} | {:error, Error.t()}
  def write(sink, tree, opts \\ []) when is_list(opts) do
    with {:ok, iodata} <- document(tree, opts) do
      Sink.put(sink, iodata)
    end
  end

  defp document(tree, opts) do
    ctx = %{indent: 0, blocks: [], opts: opts}

    with {:ok, body, ctx} <- emit(normalize(tree), ctx) do
      yaml = [
        "#ASDF 1.0.0\n#ASDF_STANDARD 1.5.0\n%YAML 1.1\n%TAG ! tag:stsci.edu:asdf/\n--- ",
        body,
        "\n...\n"
      ]

      {:ok, yaml ++ blocks_and_index(yaml, ctx.blocks, opts)}
    end
  end

  defp normalize(%Tagged{} = tagged), do: tagged
  defp normalize(map) when is_map(map), do: %Tagged{tag: @asdf_root, value: map}
  defp normalize(other), do: other

  defp blocks_and_index(_yaml, [], _opts), do: []

  defp blocks_and_index(yaml, payloads, opts) do
    start = IO.iodata_to_binary(yaml) |> byte_size()
    compression = Keyword.get(opts, :compression, :none)

    {chunks, offsets, _at} =
      Enum.reduce(payloads, {[], [], start}, fn payload, {chunks, offsets, at} ->
        {stored, data_size} = pack(payload, compression)

        header =
          Block.encode(
            used_size: byte_size(stored),
            data_size: data_size,
            compression: compression,
            checksum: :crypto.hash(:md5, stored)
          )

        {[chunks, header, stored], [at | offsets], at + byte_size(header) + byte_size(stored)}
      end)

    [chunks, index(Enum.reverse(offsets))]
  end

  defp pack(payload, :none), do: {payload, byte_size(payload)}
  defp pack(payload, :zlib), do: {:zlib.compress(payload), byte_size(payload)}

  defp index(offsets) do
    lines = Enum.map(offsets, &["- ", Integer.to_string(&1), "\n"])
    ["#ASDF BLOCK INDEX\n%YAML 1.1\n---\n", lines, "...\n"]
  end

  defp emit(%Tagged{tag: tag, value: value}, ctx) do
    with {:ok, body, child} <- emit(value, child(ctx, value)) do
      {:ok, [pad(ctx.indent), shorthand(tag), spacer(value), body], %{child | indent: ctx.indent}}
    end
  end

  defp emit(%Array{} = array, ctx) do
    emit_array(array, ctx)
  end

  defp emit(%Float32{} = value, ctx), do: {:ok, scalar(Float32.to_float(value)), ctx}
  defp emit(%Float16{} = value, ctx), do: {:ok, scalar(Float16.to_float(value)), ctx}

  defp emit(map, ctx) when is_map(map) do
    emit_map(map, ctx)
  end

  defp emit(list, ctx) when is_list(list) do
    emit_list(list, ctx)
  end

  defp emit(value, ctx)
       when is_nil(value) or is_boolean(value) or is_number(value) or is_binary(value) do
    {:ok, scalar(value), ctx}
  end

  defp emit(other, _ctx) do
    Error.wrap(reason: :unsupported_write, message: "cannot write #{inspect(other)}")
  end

  defp emit_map(map, ctx) when map_size(map) == 0, do: {:ok, "{}", ctx}

  defp emit_map(map, ctx) do
    keys = map |> Map.keys() |> Enum.sort()

    if Enum.all?(keys, &is_binary/1) do
      write_keys(keys, map, ctx, [])
    else
      Error.wrap(reason: :invalid_key, message: "mapping keys must be strings when writing")
    end
  end

  defp write_keys([], _map, ctx, lines), do: {:ok, Enum.reverse(lines), ctx}

  defp write_keys([key | keys], map, ctx, lines) do
    with {:ok, body, child} <- emit(Map.fetch!(map, key), %{ctx | indent: ctx.indent + 1}) do
      line = [pad(ctx.indent), quote_text(key), ":", field(body), "\n"]
      write_keys(keys, map, %{ctx | blocks: child.blocks}, [line | lines])
    end
  end

  defp emit_list([], ctx), do: {:ok, "[]", ctx}

  defp emit_list(list, ctx) do
    write_items(list, ctx, [])
  end

  defp write_items([], ctx, lines), do: {:ok, Enum.reverse(lines), ctx}

  defp write_items([item | rest], ctx, lines) do
    with {:ok, body, child} <- emit(item, %{ctx | indent: ctx.indent + 1}) do
      line = [pad(ctx.indent), "- ", item_text(body), "\n"]
      write_items(rest, %{ctx | blocks: child.blocks}, [line | lines])
    end
  end

  defp emit_array(%Array{source: {:external, uri}} = array, ctx) do
    with :ok <- external_ok?(uri, ctx.opts) do
      mapping = %{
        "source" => uri,
        "datatype" => dtype_name(array.datatype),
        "byteorder" => order_name(array.byteorder),
        "shape" => array.shape
      }

      emit(%Tagged{tag: ndarray_tag(array), value: mapping}, ctx)
    end
  end

  defp emit_array(%Array{source: :inline, datatype: :inferred, inline: data}, ctx) do
    emit(%Tagged{tag: @core <> "core/ndarray-1.0.0", value: data}, ctx)
  end

  defp emit_array(%Array{} = array, ctx) do
    with {:ok, values} <- values_of(array),
         {:ok, payload} <- pack_values(values, array) do
      index = length(ctx.blocks)

      mapping = %{
        "source" => index,
        "datatype" => dtype_name(array.datatype),
        "byteorder" => order_name(array.byteorder),
        "shape" => array.shape
      }

      emit(%Tagged{tag: ndarray_tag(array), value: mapping}, %{
        ctx
        | blocks: ctx.blocks ++ [payload]
      })
    end
  end

  defp values_of(%Array{source: :inline, inline: data}), do: {:ok, data}

  defp values_of(%Array{} = array) do
    Array.to_list(array)
  end

  defp external_ok?(uri, opts) do
    root = Keyword.get(opts, :external_root)

    cond do
      Keyword.get(opts, :allow_external, false) != true ->
        Error.wrap(
          reason: :external_disabled,
          message: "external ndarray paths are not written unless allow_external: true"
        )

      not is_binary(root) ->
        Error.wrap(reason: :external_disabled, message: "allow_external requires external_root")

      String.contains?(uri, "://") or String.starts_with?(uri, "/") ->
        Error.wrap(
          reason: :external_disabled,
          message: "external ndarray URI must be a relative path"
        )

      Enum.member?(Path.split(uri), "..") ->
        Error.wrap(
          reason: :external_disabled,
          message: "external ndarray path must not contain .."
        )

      under_root?(uri, root) ->
        :ok

      true ->
        Error.wrap(reason: :external_disabled, message: "external ndarray path escapes #{root}")
    end
  end

  defp under_root?(uri, root) do
    root = Path.expand(root)
    expanded = Path.expand(uri, root)
    expanded == root or String.starts_with?(expanded, root <> "/")
  end

  defp pack_values(values, array) do
    flat = flatten(values, array.shape)
    item = pack_one(flat, array.datatype, array.byteorder)

    case item do
      {:ok, bins} -> {:ok, IO.iodata_to_binary(bins)}
      {:error, _} = error -> error
    end
  end

  defp flatten(value, []), do: [value]

  defp flatten(list, [_ | dims]) when is_list(list) do
    Enum.flat_map(list, &flatten(&1, dims))
  end

  defp flatten(_value, _shape) do
    []
  end

  defp pack_one(values, datatype, order) do
    Enum.reduce_while(values, {:ok, []}, fn value, {:ok, acc} ->
      case pack_value(value, datatype, order) do
        {:ok, bin} -> {:cont, {:ok, [acc, bin]}}
        {:error, _} = error -> {:halt, error}
      end
    end)
  end

  defp pack_value(value, {:int, bits, signed}, order) when is_integer(value) do
    if fits?(value, bits, signed) do
      {:ok, int_bits(value, bits, signed, order)}
    else
      Error.wrap(
        reason: :unsupported_write,
        message: "integer #{value} does not fit #{bits} bits"
      )
    end
  end

  defp pack_value(value, {:float, 64}, :little) when is_float(value),
    do: {:ok, <<value::float-little-64>>}

  defp pack_value(value, {:float, 64}, :big) when is_float(value),
    do: {:ok, <<value::float-big-64>>}

  defp pack_value(%Float32{bits: bits}, {:float, 32}, :little),
    do: {:ok, <<bits::unsigned-little-32>>}

  defp pack_value(%Float32{bits: bits}, {:float, 32}, :big), do: {:ok, <<bits::unsigned-big-32>>}

  defp pack_value(%Float16{bits: bits}, {:float, 16}, :little),
    do: {:ok, <<bits::unsigned-little-16>>}

  defp pack_value(%Float16{bits: bits}, {:float, 16}, :big), do: {:ok, <<bits::unsigned-big-16>>}
  defp pack_value(false, :bool, _order), do: {:ok, <<0>>}
  defp pack_value(true, :bool, _order), do: {:ok, <<1>>}

  defp pack_value(value, {:ascii, n}, _order) when is_binary(value) and byte_size(value) == n,
    do: {:ok, value}

  defp pack_value(value, datatype, _order) do
    Error.wrap(
      reason: :unsupported_write,
      message: "cannot pack #{inspect(value)} as #{inspect(datatype)}"
    )
  end

  defp fits?(value, bits, :signed) do
    limit = Bitwise.bsl(1, bits - 1)
    value >= -limit and value < limit
  end

  defp fits?(value, bits, :unsigned) do
    value >= 0 and value < Bitwise.bsl(1, bits)
  end

  defp int_bits(value, bits, :signed, :little), do: <<value::signed-little-integer-size(bits)>>
  defp int_bits(value, bits, :signed, :big), do: <<value::signed-big-integer-size(bits)>>

  defp int_bits(value, bits, :unsigned, :little),
    do: <<value::unsigned-little-integer-size(bits)>>

  defp int_bits(value, bits, :unsigned, :big), do: <<value::unsigned-big-integer-size(bits)>>

  defp dtype_name({:int, bits, :signed}), do: "int#{bits}"
  defp dtype_name({:int, bits, :unsigned}), do: "uint#{bits}"
  defp dtype_name({:float, bits}), do: "float#{bits}"
  defp dtype_name(:bool), do: "bool8"
  defp dtype_name({:ascii, n}), do: ["ascii", n]
  defp dtype_name(other), do: other

  defp ndarray_tag(%Array{datatype: {:float, 16}}), do: @core <> "core/ndarray-1.1.0"
  defp ndarray_tag(_array), do: @core <> "core/ndarray-1.0.0"

  defp order_name(:little), do: "little"
  defp order_name(_), do: "big"

  defp shorthand(@core <> rest), do: ["!", rest]
  defp shorthand(tag), do: ["!<", tag, ">"]

  defp child(ctx, value) when is_map(value) or is_list(value), do: %{ctx | indent: ctx.indent + 1}
  defp child(ctx, _value), do: ctx

  defp spacer(value) when is_map(value) or is_list(value), do: "\n"
  defp spacer(_value), do: " "

  defp field(body) do
    text = IO.iodata_to_binary(body)
    if String.contains?(text, "\n"), do: ["\n", text], else: [" ", text]
  end

  defp item_text(body) do
    text = IO.iodata_to_binary(body)

    if String.contains?(text, "\n") do
      [first | rest] = String.split(text, "\n")
      [first, Enum.map(rest, &["\n", &1])]
    else
      text
    end
  end

  defp scalar(nil), do: "null"
  defp scalar(true), do: "true"
  defp scalar(false), do: "false"
  defp scalar(value) when is_integer(value), do: Integer.to_string(value)

  defp scalar(value) when is_float(value) do
    text = :erlang.float_to_binary(value, [:compact, decimals: 16])

    cond do
      String.contains?(text, ".") -> text
      String.contains?(text, "e") -> String.replace(text, "e", ".0e")
      true -> text <> ".0"
    end
  end

  defp scalar(value) when is_binary(value), do: quote_text(value)

  defp quote_text(value) do
    if plain_identifier?(value) and Scalar.resolve_plain(value) == value do
      value
    else
      ["\"", escape(value), "\""]
    end
  end

  defp plain_identifier?(value), do: value =~ ~r/^[A-Za-z_][A-Za-z0-9_]*$/

  defp escape(value) do
    value
    |> String.replace("\\", "\\\\")
    |> String.replace("\"", "\\\"")
    |> String.replace("\n", "\\n")
    |> String.replace("\r", "\\r")
    |> String.replace("\t", "\\t")
  end

  defp pad(indent), do: String.duplicate("  ", indent)
end
