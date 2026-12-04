defmodule ASDF.PythonASDF do
  @moduledoc """
  Optional oracle against Python asdf 6.0.0.

  `status/0` is `:not_installed` unless `python3 -c "import asdf"` imports
  exactly version 6.0.0. A different version is not used. Nothing here
  installs the package.
  """

  @pinned "6.0.0"

  def status do
    case run(["-c", "import asdf; print(asdf.__version__)"]) do
      {:ok, @pinned} -> {:ok, @pinned}
      {:ok, other} -> {:wrong_version, other}
      :missing -> :not_installed
    end
  end

  defp run(args) do
    case System.cmd("python3", args, stderr_to_stdout: true) do
      {out, 0} -> {:ok, String.trim(out)}
      _ -> :missing
    end
  rescue
    ErlangError -> :missing
  end
end
