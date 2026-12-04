defmodule Mix.Tasks.Tutorials.Check do
  use Mix.Task

  @shortdoc "Check tutorial fences and relative links"

  @moduledoc """
  Checks Markdown under `tutorials/`.

  Fenced code blocks must be closed. A relative link must point at a file
  in the repository. An article whose status is `draft` or `ready` must
  not still say `placeholder:`.
  """

  @doc """
  Checks every Markdown file under `tutorials/`.

  `args` is ignored. A closed fence, a relative link that exists, and an
  absolute or empty link are accepted. `draft` and `ready` articles that
  still contain `placeholder:` are rejected.

  Prints `tutorials.check: N files` and returns `:ok` when every file
  passes. Otherwise prints one problem per line to stderr and raises
  `Mix.Error`.

  ## Examples

      iex> ExUnit.CaptureIO.capture_io(fn -> Mix.Tasks.Tutorials.Check.run([]) end) =~ "tutorials.check:"
      true
  """
  @impl Mix.Task
  def run(_args) do
    files = Path.wildcard("tutorials/**/*.md")
    problems = Enum.flat_map(files, &check/1)

    if problems == [] do
      Mix.shell().info("tutorials.check: #{length(files)} files")
    else
      Enum.each(problems, &Mix.shell().error/1)
      Mix.raise("#{length(problems)} tutorial problem(s)")
    end
  end

  defp check(path) do
    text = File.read!(path)
    fence_problems(path, text) ++ link_problems(path, text) ++ placeholder_problems(path, text)
  end

  defp fence_problems(path, text) do
    count = text |> String.split("\n") |> Enum.count(&fence_line?/1)

    if rem(count, 2) == 0 do
      []
    else
      ["#{path}: odd number of code fences (#{count})"]
    end
  end

  defp fence_line?(line), do: String.starts_with?(String.trim_leading(line), "```")

  defp link_problems(path, text) do
    Regex.scan(~r/\[[^\]]*\]\(([^)]+)\)/, text)
    |> Enum.flat_map(fn [_all, target] -> missing_link(path, target) end)
  end

  defp missing_link(_path, "http" <> _), do: []
  defp missing_link(_path, "https" <> _), do: []
  defp missing_link(_path, "#" <> _), do: []

  defp missing_link(path, target) do
    target = target |> String.split("#") |> hd() |> String.trim()

    if target == "" do
      []
    else
      resolved = path |> Path.dirname() |> Path.join(target) |> Path.expand()

      if File.exists?(resolved) do
        []
      else
        ["#{path}: missing relative link #{target}"]
      end
    end
  end

  defp placeholder_problems(path, text) do
    status = status_of(text)

    if status in ["draft", "ready"] and String.contains?(text, "placeholder:") do
      ["#{path}: status #{status} still contains placeholder:"]
    else
      []
    end
  end

  defp status_of(text) do
    case Regex.run(~r/^status:\s*(\w+)/m, text) do
      [_, status] -> status
      _ -> nil
    end
  end
end
