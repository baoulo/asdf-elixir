defmodule ASDF.WriterTest do
  use ExUnit.Case, async: true

  alias ASDF.Array
  alias ASDF.Error
  alias ASDF.Float32
  alias ASDF.Tagged

  test "the committed written fixture opens" do
    path = Path.expand("../fixtures/written_tree.asdf", __DIR__)
    assert {:ok, handle} = ASDF.open(path)

    assert {:ok, %Tagged{value: %{"hello" => "world", "count" => 2, "values" => [1, 2]}}} =
             ASDF.tree(handle)

    ASDF.close(handle)
  end

  test "quotes YAML 1.1 boolean and null words so they stay strings" do
    tree = %{"on" => "yes", "off" => "null", "count" => "010"}

    assert {:ok, binary} = ASDF.write(:binary, tree)
    assert binary =~ "\"on\":"
    assert {:ok, handle} = ASDF.open({:binary, binary})
    assert {:ok, %Tagged{value: ^tree}} = ASDF.tree(handle)
    ASDF.close(handle)
  end

  test "round trips nested values and an unknown tag" do
    tree = %{
      "hello" => "world",
      "count" => 2,
      "ok" => true,
      "missing" => nil,
      "nested" => %{"a" => [1, "x"]},
      "custom" => %Tagged{tag: "tag:example.com:note", value: "kept"}
    }

    assert {:ok, binary} = ASDF.write(:binary, tree)
    assert {:ok, handle} = ASDF.open({:binary, binary})

    assert {:ok, %Tagged{tag: "tag:stsci.edu:asdf/core/asdf-1.1.0", value: value}} =
             ASDF.tree(handle)

    assert value["hello"] == "world"
    assert value["count"] == 2
    assert value["ok"] == true
    assert value["missing"] == nil
    assert value["nested"] == %{"a" => [1, "x"]}
    assert %Tagged{tag: "tag:example.com:note", value: "kept"} = value["custom"]
    ASDF.close(handle)
  end

  test "round trips endianness, zlib, and an empty array" do
    little = array({:int, 32, :signed}, [3], :little, [1, 2, 3])
    assert {:ok, binary} = ASDF.write(:binary, %{"data" => little})
    assert {:ok, handle} = ASDF.open({:binary, binary})
    assert {:ok, loaded} = ASDF.read(handle, ["data"])
    assert loaded.byteorder == :little
    assert {:ok, [1, 2, 3]} = Array.to_list(loaded)
    ASDF.close(handle)

    assert {:ok, binary} = ASDF.write(:binary, %{"data" => little}, compression: :zlib)
    assert {:ok, handle} = ASDF.open({:binary, binary})
    assert {:ok, [block]} = ASDF.blocks(handle)
    assert block.compression == :zlib
    assert {:ok, loaded} = ASDF.read(handle, ["data"])
    assert {:ok, [1, 2, 3]} = Array.to_list(loaded)
    ASDF.close(handle)

    empty = array({:int, 32, :signed}, [0], :little, [])
    assert {:ok, binary} = ASDF.write(:binary, %{"data" => empty})
    assert {:ok, handle} = ASDF.open({:binary, binary})
    assert {:ok, loaded} = ASDF.read(handle, ["data"])
    assert {:ok, []} = Array.to_list(loaded)
    ASDF.close(handle)
  end

  test "keeps float32 bits and a float64 value" do
    bits = array({:float, 32}, [1], :big, [%Float32{bits: 0x3F800000}])
    wide = array({:float, 64}, [1], :little, [1.5])

    assert {:ok, binary} = ASDF.write(:binary, %{"bits" => bits, "wide" => wide})
    assert {:ok, handle} = ASDF.open({:binary, binary})
    assert {:ok, loaded} = ASDF.read(handle, ["bits"])
    assert {:ok, [%Float32{bits: 0x3F800000}]} = Array.to_list(loaded)
    assert {:ok, loaded} = ASDF.read(handle, ["wide"])
    assert {:ok, [1.5]} = Array.to_list(loaded)
    ASDF.close(handle)
  end

  test "external paths stay closed unless they are relative and under the root" do
    external = %Array{
      datatype: {:int, 32, :signed},
      shape: [1],
      byteorder: :little,
      source: {:external, "data.bin"},
      offset: 0,
      strides: nil,
      inline: nil,
      block: nil,
      io: nil
    }

    assert {:error, %Error{reason: :external_disabled}} =
             ASDF.write(:binary, %{"data" => external})

    assert {:error, %Error{reason: :external_disabled}} =
             ASDF.write(
               :binary,
               %{"data" => %{external | source: {:external, "nested/../../data.bin"}}},
               allow_external: true,
               external_root: "/tmp"
             )

    root = Path.join(System.tmp_dir!(), "asdf-elixir-ext-#{System.unique_integer([:positive])}")
    File.mkdir_p!(root)

    assert {:ok, binary} =
             ASDF.write(:binary, %{"data" => external}, allow_external: true, external_root: root)

    assert {:ok, handle} = ASDF.open({:binary, binary})
    assert {:ok, %Array{source: {:external, "data.bin"}} = loaded} = ASDF.read(handle, ["data"])
    assert {:error, %Error{reason: :external_disabled}} = Array.to_list(loaded)
    ASDF.close(handle)
  end

  defp array(datatype, shape, order, inline) do
    %Array{
      datatype: datatype,
      shape: shape,
      byteorder: order,
      source: :inline,
      offset: 0,
      strides: nil,
      inline: inline,
      block: nil,
      io: nil
    }
  end
end
