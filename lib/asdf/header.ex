defmodule ASDF.Header do
  @moduledoc """
  The `#ASDF <file-format-version>` line and the comment lines that follow it.

  File format version `1.0.z` is the only layout this library parses. The
  optional `#ASDF_STANDARD <version>` comment records the specification
  version. It is not part of the header grammar in the file-layout chapter;
  the versioning chapter shows it as the comment that carries that version.
  """

  alias ASDF.Error
  alias ASDF.Limits

  defstruct [:format_version, :standard_version, :bytes, comments: []]

  @type version :: {non_neg_integer(), non_neg_integer(), non_neg_integer()}

  @type t :: %__MODULE__{
          format_version: version(),
          standard_version: version() | nil,
          bytes: non_neg_integer(),
          comments: [String.t()]
        }

  @version_re ~r/\A(0|[1-9]\d*)\.(0|[1-9]\d*)\.(0|[1-9]\d*)\z/

  @doc """
  Parses a header from the front of `binary`.

  Returns the number of bytes consumed, including the header newline and any
  following comment lines. Bytes after the comments are left for the tree or
  the first block.
  """
  @spec parse(binary(), keyword()) :: {:ok, t()} | {:error, Error.t()}
  def parse(binary, opts \\ []) when is_binary(binary) and is_list(opts) do
    with {:ok, limits} <- fetch_limits(opts),
         {:ok, version, offset} <- format_line(binary, limits),
         {:ok, standard, comments, offset} <- comments(binary, offset, limits, nil, []) do
      {:ok,
       %__MODULE__{
         format_version: version,
         standard_version: standard,
         bytes: offset,
         comments: Enum.reverse(comments)
       }}
    end
  end

  @doc """
  Like `parse/2`, but raises `ASDF.Error`.
  """
  @spec parse!(binary(), keyword()) :: t()
  def parse!(binary, opts \\ []) when is_binary(binary) do
    case parse(binary, opts) do
      {:ok, header} -> header
      {:error, %Error{} = error} -> raise error
    end
  end

  defp fetch_limits(opts) do
    case Keyword.get(opts, :limits) do
      nil ->
        {:ok, Limits.default()}

      %Limits{} = limits ->
        {:ok, limits}

      other when is_list(other) ->
        Limits.new(other)

      other ->
        Error.wrap(
          reason: :invalid_limit,
          message: "limits must be a keyword list or %ASDF.Limits{}, got #{inspect(other)}"
        )
    end
  end

  defp format_line(binary, limits) do
    case next_line(binary, 0, limits.max_header_line_bytes) do
      {:ok, line, offset} -> classify_header_line(line, offset)
      {:error, :truncated} -> missing_newline(binary)
      {:error, :line_too_long} -> header_line_too_long(binary, limits)
    end
  end

  defp classify_header_line(line, offset) do
    cond do
      not asdf_prefix?(line) -> not_asdf()
      not String.valid?(line) -> invalid_header_encoding()
      true -> accept_version(line, offset)
    end
  end

  defp accept_version(line, offset) do
    case header_version(line) do
      {:ok, version} -> {:ok, version, offset}
      {:error, reason} -> header_error(reason)
    end
  end

  defp missing_newline(binary) do
    if asdf_prefix?(binary) do
      Error.wrap(
        reason: :truncated_header,
        offset: 0,
        line: 1,
        message: "ASDF header line is missing its terminating newline"
      )
    else
      not_asdf()
    end
  end

  defp header_line_too_long(binary, limits) do
    if asdf_prefix?(binary) do
      Error.wrap(
        reason: :line_too_long,
        offset: 0,
        line: 1,
        message: "ASDF header line exceeds #{limits.max_header_line_bytes} bytes"
      )
    else
      not_asdf()
    end
  end

  defp invalid_header_encoding do
    Error.wrap(
      reason: :invalid_encoding,
      offset: 0,
      line: 1,
      message: "ASDF header line is not valid UTF-8"
    )
  end

  defp header_version(line) do
    case String.split(line, ~r/[ \t]+/, trim: true) do
      ["#ASDF", version] ->
        case version_tuple(version) do
          {:ok, {1, 0, _patch} = parsed} -> {:ok, parsed}
          {:ok, other} -> {:error, {:unsupported, other}}
          :error -> {:error, :invalid}
        end

      _ ->
        {:error, :invalid}
    end
  end

  defp header_error({:unsupported, version}) do
    Error.wrap(
      reason: :unsupported_format_version,
      offset: 0,
      line: 1,
      message:
        "unsupported ASDF file format version #{format_version(version)}; only 1.0.z is supported"
    )
  end

  defp header_error(:invalid), do: not_asdf()

  defp comments(binary, offset, limits, standard, acc) do
    if length(acc) >= limits.max_comment_lines do
      Error.wrap(
        reason: :too_many_comments,
        offset: offset,
        message:
          "more than #{limits.max_comment_lines} comment lines between the header and the tree"
      )
    else
      read_comment(binary, offset, limits, standard, acc)
    end
  end

  defp read_comment(binary, offset, limits, standard, acc) do
    case next_line(binary, offset, limits.max_header_line_bytes) do
      {:ok, "#" <> rest = line, next} ->
        accept_comment(binary, line, rest, next, limits, standard, acc)

      {:ok, _line, _next} ->
        {:ok, standard, acc, offset}

      {:error, :truncated} ->
        if comment_prefix?(binary, offset) do
          Error.wrap(
            reason: :truncated_header,
            offset: offset,
            message: "comment line is missing its terminating newline"
          )
        else
          {:ok, standard, acc, offset}
        end

      {:error, :line_too_long} ->
        if comment_prefix?(binary, offset) do
          Error.wrap(
            reason: :line_too_long,
            offset: offset,
            message: "comment line exceeds #{limits.max_header_line_bytes} bytes"
          )
        else
          {:ok, standard, acc, offset}
        end
    end
  end

  defp accept_comment(binary, line, rest, next, limits, standard, acc) do
    if String.valid?(line) do
      case standard_version(rest) do
        {:ok, _version} when not is_nil(standard) ->
          Error.wrap(
            reason: :duplicate_standard_version,
            offset: next,
            message: "ASDF file contains more than one #ASDF_STANDARD comment"
          )

        {:ok, version} ->
          comments(binary, next, limits, version, [line | acc])

        :skip ->
          comments(binary, next, limits, standard, [line | acc])
      end
    else
      Error.wrap(
        reason: :invalid_encoding,
        offset: next,
        message: "comment line is not valid UTF-8"
      )
    end
  end

  defp comment_prefix?(binary, offset) do
    byte_size(binary) > offset and binary_part(binary, offset, 1) == "#"
  end

  defp standard_version("ASDF_STANDARD" <> rest) do
    candidate = String.trim(rest)

    if String.contains?(candidate, [" ", "\t"]) do
      :skip
    else
      case version_tuple(candidate) do
        {:ok, version} -> {:ok, version}
        :error -> :skip
      end
    end
  end

  defp standard_version(_rest), do: :skip

  defp version_tuple(text) do
    case Regex.run(@version_re, text) do
      [_, major, minor, patch] ->
        {:ok, {String.to_integer(major), String.to_integer(minor), String.to_integer(patch)}}

      _ ->
        :error
    end
  end

  defp next_line(binary, offset, max_len) do
    size = byte_size(binary)

    if offset >= size do
      {:error, :truncated}
    else
      window = min(size - offset, max_len + 1)
      chunk = binary_part(binary, offset, window)

      case :binary.match(chunk, "\n") do
        :nomatch when window <= max_len ->
          {:error, :truncated}

        :nomatch ->
          {:error, :line_too_long}

        {pos, 1} ->
          raw = binary_part(binary, offset, pos)
          {:ok, strip_cr(raw), offset + pos + 1}
      end
    end
  end

  defp strip_cr(line) do
    size = byte_size(line)

    if size > 0 and binary_part(line, size - 1, 1) == "\r" do
      binary_part(line, 0, size - 1)
    else
      line
    end
  end

  defp asdf_prefix?(<<"#ASDF", _::binary>>), do: true
  defp asdf_prefix?(_binary), do: false

  defp not_asdf do
    Error.wrap(
      reason: :not_asdf,
      offset: 0,
      line: 1,
      message: "input does not start with an #ASDF file-format header"
    )
  end

  defp format_version({major, minor, patch}), do: "#{major}.#{minor}.#{patch}"
end
