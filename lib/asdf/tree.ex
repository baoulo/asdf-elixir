defmodule ASDF.Tree do
  @moduledoc """
  Finds the YAML tree between the header and the first block.

  The document ends at a line that is `...`. Only `max_tree_bytes` are read.
  Block magic as the first non-space content means the file has no tree.
  """

  alias ASDF.Error
  alias ASDF.Limits
  alias ASDF.Source

  @magic <<0xD3, "BLK">>
  @markers ["\n...\r\n", "\r\n...\r\n", "\n...\n", "\r\n...\n"]

  @doc """
  Finds the YAML document that starts at `start`.

  `source` is an `%ASDF.Source{}`. `start` is the byte after the header.
  `limits` is an `%ASDF.Limits{}`. The document ends at a line that is `...`.
  At most `max_tree_bytes` are read.

  Returns `{:ok, tree, body_offset}`. `tree` is the document binary, or `nil`
  when the next non-space content is a block. `body_offset` is the absolute
  byte where blocks begin. A start past the end of the source is
  `reason: :offset_out_of_range`. Content that is neither YAML nor a block is
  `reason: :unexpected_content`. A file that ends before the `...` line is
  `reason: :truncated_tree`. A tree longer than the limit is
  `reason: :tree_too_large`. Does not raise.

  ## Examples

      iex> binary = "#ASDF 1.0.0\\n%YAML 1.1\\n---\\nhello: world\\n...\\n"
      ...> {:ok, source} = ASDF.Source.open({:binary, binary})
      ...> {:ok, header} = ASDF.Header.parse(binary)
      ...> {:ok, tree, offset} = ASDF.Tree.locate(source, header.bytes, ASDF.Limits.default())
      ...> {String.contains?(tree, "hello: world"), offset == byte_size(binary)}
      {true, true}

      iex> {:ok, source} = ASDF.Source.open({:binary, "ab"})
      ...> {:error, error} = ASDF.Tree.locate(source, 3, ASDF.Limits.default())
      ...> error.reason
      :offset_out_of_range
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
        scan_body(source, start, limits)
    end
  end

  @chunk 65_536

  defp scan_body(source, offset, _limits) when offset >= source.size do
    {:ok, nil, offset}
  end

  defp scan_body(source, offset, limits) do
    want = min(@chunk, source.size - offset)

    with {:ok, chunk} <- Source.pread(source, offset, want) do
      case skip_ws(chunk, 0) do
        :exhausted ->
          scan_body(source, offset + byte_size(chunk), limits)

        index ->
          maybe_reread(source, chunk, offset, index, limits)
      end
    end
  end

  defp maybe_reread(source, chunk, offset, index, limits) do
    remaining = byte_size(chunk) - index
    at_end = offset + byte_size(chunk) >= source.size

    if remaining < 8 and not at_end do
      scan_body(source, offset + index, limits)
    else
      classify_chunk(source, chunk, offset, index, limits)
    end
  end

  defp classify_chunk(source, chunk, offset, index, limits) do
    at = offset + index

    cond do
      magic_at?(chunk, index) ->
        {:ok, nil, at}

      tree_start?(chunk, index) ->
        read_tree(source, at, at, <<>>, limits.max_tree_bytes)

      true ->
        Error.wrap(
          reason: :unexpected_content,
          offset: at,
          source: Source.label(source),
          message: "expected a YAML tree or a block after the ASDF header"
        )
    end
  end

  defp read_tree(source, pos, start, acc, max_len) do
    cond do
      byte_size(acc) > max_len ->
        too_large(start)

      pos >= source.size ->
        truncated(start, source)

      true ->
        take_tree_chunk(source, pos, start, acc, max_len)
    end
  end

  defp take_tree_chunk(source, pos, start, acc, max_len) do
    want = min(@chunk, source.size - pos)

    with {:ok, chunk} <- Source.pread(source, pos, want) do
      combined = acc <> chunk

      case find_end(combined) do
        {:ok, length} when length <= max_len ->
          {:ok, :binary.copy(binary_part(combined, 0, length)), start + length}

        {:ok, _length} ->
          too_large(start)

        :nomatch when byte_size(combined) > max_len ->
          too_large(start)

        :nomatch ->
          read_tree(source, pos + byte_size(chunk), start, combined, max_len)
      end
    end
  end

  defp too_large(offset) do
    Error.wrap(
      reason: :tree_too_large,
      offset: offset,
      message: "YAML tree exceeds the configured byte limit before the document end marker"
    )
  end

  defp truncated(offset, source) do
    Error.wrap(
      reason: :truncated_tree,
      offset: offset,
      source: Source.label(source),
      message: "YAML tree is missing the closing ... line"
    )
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
