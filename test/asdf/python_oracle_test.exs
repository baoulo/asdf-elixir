defmodule ASDF.PythonOracleTest do
  use ExUnit.Case, async: false

  test "python asdf 6.0.0 is the pinned oracle" do
    case ASDF.PythonASDF.status() do
      :not_installed ->
        assert ASDF.PythonASDF.status() == :not_installed

      {:wrong_version, version} ->
        flunk(
          "python asdf #{version} is installed; the oracle is pinned to 6.0.0 and was not run"
        )

      {:ok, "6.0.0"} ->
        assert {:ok, _} = compare_scalars()
    end
  end

  defp compare_scalars do
    tree = %{"count" => 2, "hello" => "world", "ok" => true}

    path =
      Path.join(
        System.tmp_dir!(),
        "asdf-elixir-oracle-#{System.unique_integer([:positive])}.asdf"
      )

    :ok = ASDF.write!(path, tree)
    {out, 0} = System.cmd("python3", ["-c", python_dump(), path], stderr_to_stdout: true)
    assert String.contains?(out, ~s("count": 2))
    assert String.contains?(out, ~s("hello": "world"))
    assert String.contains?(out, ~s("ok": true))
    File.rm(path)
    {:ok, :compared}
  end

  defp python_dump do
    ~s|import asdf,json,sys
with asdf.open(sys.argv[1]) as af:
    tree={k: af.tree[k] for k in ("count","hello","ok")}
    print(json.dumps(tree))|
  end
end
