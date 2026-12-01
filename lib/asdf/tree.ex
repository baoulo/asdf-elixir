defmodule ASDF.Tree do
  @moduledoc """
  Finds the YAML tree between the header and the first block.

  The search follows the file-layout chapter: the document ends at a line
  that is `...`. Only `max_tree_bytes` are read. A block magic before that
  marker means the tree was not closed.
  """

  alias ASDF.Error
  alias ASDF.Limits
  alias ASDF.Source

  @magic <<0xD3, "BLK">>
  @markers ["\n...\r\n", "\r\n...\r\n", "\n...\n", "\r\n...\n"]

  @doc """
  Returns `{tree_binary_or_nil, body_offset}`.

  `body_offset` is absolute. `tree_binary` is nil when the file has no tree.
  """
  @spec locate(Source.t(), non_neg_integer(), Limits.t()) ::
          {:ok, binary() | nil, non_neg_integer()} | {:error, Error.t()}
  def locate(source, start, limits) do
    remaining = source.size - start

    cond do
      remaining < 0 ->
        Error.wrap(
          reason: :offset_out_of_range,
          offset: start,
          source: Source.label(source),
          message: "header ends past the source"
        )

      remaining == 0 ->
        {:ok, nil, start}

      true ->
        read_window(source, start, min(remaining, limits.max_tree_bytes), remaining)
    end
  end

  defp read_window(source, start, window_len, remaining) do
    with {:ok, window} <- Source.pread(source, start, window_len) do
      classify(source, window, start, remaining)
    end
  end

  defp classify(source, window, start, remaining) do
    case skip_ws(window, 0) do
      :exhausted ->
        exhausted(source, start, window, remaining)

      index ->
        classify_at(source, window, start, remaining, index)
    end
  end

  defp classify_at(source, window, start, remaining, index) do
    cond do
      magic_at?(window, index) ->
        {:ok, nil, start + index}

      tree_start?(window, index) ->
        slice_tree(source, window, start, remaining, index)

      true ->
        Error.wrap(
          reason: :unexpected_content,
          offset: start + index,
          source: Source.label(source),
          message: "expected a YAML tree or a block after the ASDF header"
        )
    end
  end

  defp exhausted(_source, start, window, remaining) do
    if remaining > byte_size(window) do
      Error.wrap(
        reason: :tree_too_large,
        offset: start,
        message: "no YAML document end marker within the tree byte limit"
      )
    else
      {:ok, nil, start + byte_size(window)}
    end
  end

  defp slice_tree(source, window, start, remaining, index) do
    suffix = binary_part(window, index, byte_size(window) - index)

    case find_end(suffix) do
      {:ok, length} ->
        {:ok, binary_part(suffix, 0, length), start + index + length}

      :nomatch ->
        missing_end(source, start, window, remaining)
    end
  end

  defp missing_end(source, start, window, remaining) do
    if remaining > byte_size(window) do
      Error.wrap(
        reason: :tree_too_large,
        offset: start,
        source: Source.label(source),
        message: "YAML tree exceeds the configured byte limit before the document end marker"
      )
    else
      Error.wrap(
        reason: :truncated_tree,
        offset: start,
        source: Source.label(source),
        message: "YAML tree is missing the closing ... line"
      )
    end
  end

  defp find_end(suffix) do
    case :binary.match(suffix, @markers) do
      :nomatch ->
        :nomatch

      {pos, len} ->
        {:ok, pos + len}
    end
  end

  defp tree_start?(window, index) do
    suffix = binary_part(window, index, byte_size(window) - index)
    match?("%YAML" <> _, suffix) or match?("---" <> _, suffix)
  end

  defp magic_at?(window, index) do
    rest = byte_size(window) - index
    rest >= 4 and binary_part(window, index, 4) == @magic
  end

  defp skip_ws(window, index) when index >= byte_size(window), do: :exhausted

  defp skip_ws(window, index) do
    byte = binary_part(window, index, 1)

    if byte in [" ", "\t", "\n", "\r"] do
      skip_ws(window, index + 1)
    else
      index
    end
  end
end
