defmodule ASDF.OpenTest do
  use ExUnit.Case, async: true

  alias ASDF.Error
  alias ASDF.Tagged

  @metadata Path.expand("../fixtures/metadata.asdf", __DIR__)
  @truncated Path.expand("../fixtures/truncated_tree.asdf", __DIR__)
  @header Path.expand("../fixtures/truncated_header.asdf", __DIR__)

  test "opens the golden metadata fixture" do
    assert {:ok, handle} = ASDF.open(@metadata)
    assert {:ok, info} = ASDF.info(handle)
    assert info.format_version == {1, 0, 0}
    assert info.standard_version == {1, 5, 0}
    assert info.blocks_scanned == true
    assert info.block_count == 0
    assert info.tree_bytes > 0

    assert {:ok, %Tagged{tag: "tag:stsci.edu:asdf/core/asdf-1.1.0", value: tree} = tagged} =
             ASDF.tree(handle)

    assert tree["hello"] == "world"
    assert tree["count"] == 2
    assert tree["ok"] == true
    assert tree["missing"] == nil

    assert %Tagged{tag: "tag:stsci.edu:asdf/core/software-1.0.0", value: software} =
             tree["custom"]

    assert software["name"] == "demo"
    assert {:ok, ^tagged} = ASDF.metadata(handle)
    assert {:ok, []} = ASDF.blocks(handle)

    assert :ok = ASDF.close(handle)
    assert {:error, %Error{reason: :closed}} = ASDF.tree(handle)
    assert :ok = ASDF.close(handle)
  end

  test "opens the same fixture from a binary" do
    binary = File.read!(@metadata)
    assert {:ok, handle} = ASDF.open({:binary, binary})
    assert {:ok, %Tagged{}} = ASDF.tree(handle)
    assert :ok = ASDF.close(handle)
  end

  test "rejects a truncated tree and a truncated header" do
    assert {:error, %Error{reason: :truncated_tree}} = ASDF.open(@truncated)
    assert {:error, %Error{reason: :truncated_header}} = ASDF.open(@header)
  end

  test "does not read bytes after the tree" do
    path =
      Path.join(System.tmp_dir!(), "asdf-elixir-lazy-#{System.unique_integer([:positive])}.asdf")

    tree = "#ASDF 1.0.0\n%YAML 1.1\n---\nname: small\n...\n"
    payload = :binary.copy(<<0>>, 2_000_000)
    header = ASDF.Block.encode(used_size: 2_000_000, data_size: 2_000_000)
    File.write!(path, tree <> header <> payload)
    on_exit(fn -> File.rm(path) end)

    parent = self()

    task =
      Task.async(fn ->
        before = process_binary()
        {:ok, handle} = ASDF.open(path)
        {:ok, tree} = ASDF.tree(handle)
        loaded = process_binary() - before
        :ok = ASDF.close(handle)
        send(parent, {:tree, tree, loaded})
      end)

    Task.await(task)
    assert_received {:tree, %{"name" => "small"}, loaded}
    assert loaded < 500_000
  end

  test "a header-only file has no tree" do
    assert {:ok, handle} = ASDF.open({:binary, "#ASDF 1.0.0\n"})
    assert {:ok, nil} = ASDF.tree(handle)
    assert {:ok, %{tree_bytes: 0, blocks_scanned: true, block_count: 0}} = ASDF.info(handle)
    ASDF.close(handle)
  end

  defp process_binary do
    {:binary, bins} = Process.info(self(), :binary)

    Enum.reduce(bins, 0, fn
      {_id, size, _refc}, acc -> acc + size
      {_id, size}, acc -> acc + size
    end)
  end
end
