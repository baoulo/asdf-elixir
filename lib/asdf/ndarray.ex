defmodule ASDF.NDArray do
  @moduledoc """
  Turns `core/ndarray-1.0.0` and `core/ndarray-1.1.0` tags into `ASDF.Array`.

  The block payload is not read. Inline `data` is already in the tree, so
  those numbers are the YAML values: an inline float is an Elixir float,
  not a binary32 bit container.
  """

  alias ASDF.Array
  alias ASDF.Error
  alias ASDF.Tagged

  @tags [
    "tag:stsci.edu:asdf/core/ndarray-1.0.0",
    "tag:stsci.edu:asdf/core/ndarray-1.1.0"
  ]

  @doc """
  Replaces ndarray tags in `tree` with `%ASDF.Array{}` views.

  `tree` is a YAML value. `blocks` is the list from `ASDF.Block.scan/4`.
  `source` is the `%ASDF.Source{}` later reads use. Only
  `core/ndarray-1.0.0` and `core/ndarray-1.1.0` are replaced. Other tags go
  through `ASDF.Registry.fetch/1`. The block payload is not read.

  Returns `{:ok, tree}`. A missing block, a bad shape, a bad byte order, or
  both `source` and `data` is `{:error, %ASDF.Error{reason: :invalid_ndarray}}`.
  Does not raise.

  ## Examples

      iex> {:ok, source} = ASDF.Source.open({:binary, <<>>})
      ...> ASDF.NDArray.interpret(%{"n" => 1}, [], source)
      {:ok, %{"n" => 1}}
  """
  @spec interpret(term(), [ASDF.Block.t()], ASDF.Source.t()) ::
          {:ok, term()} | {:error, Error.t()}
  def interpret(tree, blocks, source) do
    walk(tree, %{blocks: blocks, source: source})
  end

  defp walk(%Tagged{tag: tag, value: value}, ctx) when tag in @tags do
    build(value, ctx)
  end

  defp walk(%Tagged{tag: tag, value: value}, ctx) do
    with {:ok, value} <- walk(value, ctx) do
      apply_handler(tag, value)
    end
  end

  defp walk(%_{} = other, _ctx), do: {:ok, other}

  defp walk(map, ctx) when is_map(map) do
    Enum.reduce_while(map, {:ok, %{}}, fn {key, value}, {:ok, acc} ->
      case walk(value, ctx) do
        {:ok, value} -> {:cont, {:ok, Map.put(acc, key, value)}}
        {:error, _} = error -> {:halt, error}
      end
    end)
  end

  defp walk(list, ctx) when is_list(list) do
    list
    |> Enum.reduce_while({:ok, []}, fn value, {:ok, acc} ->
      case walk(value, ctx) do
        {:ok, value} -> {:cont, {:ok, [value | acc]}}
        {:error, _} = error -> {:halt, error}
      end
    end)
    |> case do
      {:ok, acc} -> {:ok, Enum.reverse(acc)}
      error -> error
    end
  end

  defp walk(other, _ctx), do: {:ok, other}

  defp apply_handler(tag, value) do
    case ASDF.Registry.fetch(tag) do
      {:ok, module} -> module.decode(value)
      :error -> {:ok, %Tagged{tag: tag, value: value}}
    end
  end

  defp build(list, ctx) when is_list(list) do
    shape = nest_shape(list)

    {:ok,
     %Array{
       datatype: :inferred,
       shape: shape,
       byteorder: :not_applicable,
       source: :inline,
       offset: 0,
       strides: nil,
       inline: list,
       block: nil,
       io: ctx.source
     }}
  end

  defp build(map, ctx) when is_map(map) do
    cond do
      Map.has_key?(map, "source") and Map.has_key?(map, "data") ->
        Error.wrap(reason: :invalid_ndarray, message: "ndarray has both source and data")

      is_integer(map["source"]) ->
        block_array(map, ctx)

      is_binary(map["source"]) ->
        external_array(map, ctx)

      Map.has_key?(map, "data") ->
        inline_array(map, ctx)

      true ->
        Error.wrap(reason: :invalid_ndarray, message: "ndarray has neither source nor data")
    end
  end

  defp build(_other, _ctx) do
    Error.wrap(
      reason: :invalid_ndarray,
      message: "ndarray value is not a mapping or a nested list"
    )
  end

  defp block_array(map, ctx) do
    index = map["source"]

    with {:ok, block} <- fetch_block(ctx.blocks, index),
         {:ok, dtype} <- Array.parse_datatype(map["datatype"]),
         {:ok, shape} <- shape(map["shape"]),
         {:ok, order} <- byteorder(map["byteorder"], dtype),
         {:ok, strides} <- strides(map["strides"]),
         {:ok, byte_offset} <- byte_offset(map["offset"]) do
      {:ok,
       %Array{
         datatype: dtype,
         shape: shape,
         byteorder: order,
         source: {:block, index},
         offset: byte_offset,
         strides: strides,
         inline: nil,
         block: block,
         io: ctx.source
       }}
    end
  end

  defp external_array(map, ctx) do
    with {:ok, dtype} <- Array.parse_datatype(map["datatype"]),
         {:ok, shape} <- shape(map["shape"]),
         {:ok, order} <- byteorder(map["byteorder"], dtype),
         {:ok, byte_offset} <- byte_offset(map["offset"]) do
      {:ok,
       %Array{
         datatype: dtype,
         shape: shape,
         byteorder: order,
         source: {:external, map["source"]},
         offset: byte_offset,
         strides: nil,
         inline: nil,
         block: nil,
         io: ctx.source
       }}
    end
  end

  defp inline_array(map, ctx) do
    with {:ok, dtype} <- Array.parse_datatype(map["datatype"]),
         {:ok, shape} <- shape(map["shape"] || nest_shape(map["data"])),
         {:ok, order} <- byteorder(map["byteorder"], dtype) do
      {:ok,
       %Array{
         datatype: dtype,
         shape: shape,
         byteorder: order,
         source: :inline,
         offset: 0,
         strides: nil,
         inline: map["data"],
         block: nil,
         io: ctx.source
       }}
    end
  end

  defp fetch_block(blocks, index) do
    case Enum.find(blocks, &(&1.index == index)) do
      nil ->
        Error.wrap(
          reason: :invalid_ndarray,
          message: "ndarray source #{index} is not a block in this file"
        )

      block ->
        {:ok, block}
    end
  end

  defp shape(list) when is_list(list) do
    if Enum.all?(list, &(is_integer(&1) and &1 >= 0)) do
      {:ok, list}
    else
      Error.wrap(
        reason: :invalid_ndarray,
        message: "ndarray shape must be a list of non-negative integers"
      )
    end
  end

  defp shape(_), do: Error.wrap(reason: :invalid_ndarray, message: "ndarray shape is missing")

  defp byteorder(nil, _dtype), do: {:ok, :big}
  defp byteorder("big", _dtype), do: {:ok, :big}
  defp byteorder("little", _dtype), do: {:ok, :little}

  defp byteorder(other, _dtype) do
    Error.wrap(
      reason: :invalid_ndarray,
      message: "ndarray byteorder #{inspect(other)} is not big or little"
    )
  end

  defp strides(nil), do: {:ok, nil}

  defp strides(list) when is_list(list) do
    if Enum.all?(list, &is_integer/1) do
      {:ok, list}
    else
      Error.wrap(reason: :invalid_ndarray, message: "ndarray strides must be integers")
    end
  end

  defp strides(_),
    do: Error.wrap(reason: :invalid_ndarray, message: "ndarray strides are not a list")

  defp byte_offset(nil), do: {:ok, 0}
  defp byte_offset(n) when is_integer(n) and n >= 0, do: {:ok, n}

  defp byte_offset(_other) do
    Error.wrap(reason: :invalid_ndarray, message: "ndarray offset must be a non-negative integer")
  end

  defp nest_shape(list) when is_list(list) do
    case list do
      [first | _] when is_list(first) -> [length(list) | nest_shape(first)]
      _ -> [length(list)]
    end
  end

  defp nest_shape(_), do: []
end
