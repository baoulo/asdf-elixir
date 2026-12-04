defmodule Mix.Tasks.Asdf.Inspect do
  use Mix.Task

  @shortdoc "Summarize an ASDF file without reading block payloads"

  @moduledoc """
  Prints the file-format version, the `#ASDF_STANDARD` comment, the
  top-level keys, and each block's sizes.

      mix asdf.inspect path/to/file.asdf

  The last lines are one compact map. A caller could pass that map to a
  context tool such as Gnosis. This task does not depend on Gnosis and
  does not send the map anywhere. Block payloads are not decoded.
  """

  @doc """
  Prints a summary of the file at `path`.

  `args` is a one-element list containing the filesystem path. The task
  prints the format version, the standard version, the top-level keys, and
  one line per block. The last lines are one compact map. Payloads are not
  decoded.

  Returns `:ok` after a successful open. Raises `Mix.Error` when `args` is
  not one path, and when `ASDF.open/1` returns an error. The error message
  for a bad argument list is `"usage: mix asdf.inspect PATH"`.

  ## Examples

      iex> path = Path.join(System.tmp_dir!(), "asdf-inspect-doctest.asdf")
      ...> :ok = ASDF.write!(path, %{"hello" => "world"})
      ...> output = ExUnit.CaptureIO.capture_io(fn -> Mix.Tasks.Asdf.Inspect.run([path]) end)
      ...> File.rm!(path)
      ...> String.contains?(output, "format 1.0.0") and String.contains?(output, "hello")
      true

      iex> try do
      ...>   Mix.Tasks.Asdf.Inspect.run([])
      ...> rescue
      ...>   exception in Mix.Error -> exception.message
      ...> end
      "usage: mix asdf.inspect PATH"
  """
  @impl Mix.Task
  def run([path]) do
    Mix.Task.run("app.start")

    case ASDF.open(path) do
      {:ok, handle} ->
        report(path, handle)
        ASDF.close(handle)

      {:error, %ASDF.Error{} = error} ->
        Mix.raise(error.message)
    end
  end

  def run(_args) do
    Mix.raise("usage: mix asdf.inspect PATH")
  end

  defp report(path, handle) do
    {:ok, info} = ASDF.info(handle)
    {:ok, tree} = ASDF.tree(handle)
    {:ok, blocks} = ASDF.blocks(handle)
    keys = top_keys(tree)

    IO.puts("path #{path}")
    IO.puts("format #{format_version(info.format_version)}")
    IO.puts("standard #{format_version(info.standard_version)}")
    IO.puts("keys #{inspect(keys)}")

    Enum.each(blocks, fn block ->
      IO.puts(
        "block #{block.index} compression=#{block.compression} used=#{block.used_size} data=#{block.data_size}"
      )
    end)

    IO.puts("gnosis_context #{inspect(context(info, keys, blocks))}")
  end

  defp context(info, keys, blocks) do
    %{
      format: format_version(info.format_version),
      standard: format_version(info.standard_version),
      keys: keys,
      blocks:
        Enum.map(blocks, fn block ->
          %{
            index: block.index,
            compression: block.compression,
            used: block.used_size,
            data: block.data_size
          }
        end)
    }
  end

  defp top_keys(%ASDF.Tagged{value: value}), do: top_keys(value)
  defp top_keys(map) when is_map(map), do: map |> Map.keys() |> Enum.sort()
  defp top_keys(_other), do: []

  defp format_version(nil), do: "unknown"
  defp format_version({major, minor, patch}), do: "#{major}.#{minor}.#{patch}"
end
