defmodule ASDF.ErrorConditionsTest do
  use ExUnit.Case, async: true

  alias ASDF.Array
  alias ASDF.Block
  alias ASDF.Error
  alias ASDF.Float16
  alias ASDF.Header
  alias ASDF.Limits
  alias ASDF.Source
  alias ASDF.Test.MiniASDF
  alias ASDF.YAML

  test "bang readers and writers raise ASDF.Error" do
    assert_raise Error, ~r/failed to read/, fn -> ASDF.open!("nope") end

    assert {:ok, bytes} = ASDF.write(:binary, %{"ok" => true})
    handle = ASDF.open!({:binary, bytes})
    assert %ASDF.Info{} = ASDF.info!(handle)
    assert {:ok, _} = ASDF.tree(handle)
    assert :ok = ASDF.close!(handle)
    assert_raise Error, ~r/closed/, fn -> ASDF.info!(handle) end

    assert_raise Error, ~r/cannot write/, fn -> ASDF.write!(:binary, self()) end
    assert is_binary(ASDF.write!(:binary, %{"n" => 1}))
  end

  test "limits and mode options that are the wrong shape" do
    assert {:error, %Error{reason: :invalid_limit}} =
             ASDF.open({:binary, MiniASDF.document()}, limits: 1)

    assert {:error, %Error{reason: :bad_mode}} =
             ASDF.open({:binary, MiniASDF.document()}, mode: :loose)

    assert_raise Error, fn -> Limits.new!(max_depth: 0) end
  end

  test "header comment limits" do
    long = "#" <> String.duplicate("a", 40)

    assert {:error, %Error{reason: :line_too_long}} =
             Header.parse("#ASDF 1.0.0\n#{long}\n", limits: [max_header_line_bytes: 16])

    assert {:error, %Error{reason: :too_many_comments}} =
             Header.parse("#ASDF 1.0.0\n# one\n# two\n", limits: [max_comment_lines: 1])
  end

  test "source open, past-end reads, and a closed descriptor" do
    missing = Path.join(System.tmp_dir!(), "asdf-missing-#{System.unique_integer([:positive])}")
    assert {:error, %Error{reason: :io}} = Source.open(missing)
    assert {:error, %Error{reason: :bad_source}} = Source.open(:nope)

    path = Path.join(System.tmp_dir!(), "asdf-src-#{System.unique_integer([:positive])}.bin")
    File.write!(path, "abcd")
    on_exit(fn -> File.rm(path) end)

    assert {:ok, source} = Source.open(path)
    assert {:error, %Error{reason: :offset_out_of_range}} = Source.pread(source, 10, 1)
    :file.close(source.io)
    assert {:error, %Error{reason: :io}} = Source.pread(%{source | io: source.io}, 0, 1)

    assert {:error, %Error{reason: :offset_out_of_range}} =
             Source.pread(elem(Source.open({:binary, "ab"}), 1), 4, 1)
  end

  test "sink writes a path and reports a missing directory" do
    path = Path.join(System.tmp_dir!(), "asdf-sink-#{System.unique_integer([:positive])}.asdf")
    on_exit(fn -> File.rm(path) end)
    assert :ok = ASDF.write(path, %{"hello" => "world"})
    assert {:ok, _} = ASDF.open(path)

    missing =
      Path.join(System.tmp_dir!(), "asdf-no-dir-#{System.unique_integer([:positive])}/out.asdf")

    assert {:error, %Error{reason: :io}} = ASDF.write(missing, %{"a" => 1})
  end

  test "yaml typed scalars, anchors, and document limits" do
    assert {:ok, 16, []} = YAML.parse(MiniASDF.yaml("!!int \"0x10\""), [])
    assert {:ok, 8, []} = YAML.parse(MiniASDF.yaml("!!int \"010\""), [])

    assert {:error, %Error{reason: :unsupported_float}} =
             YAML.parse(MiniASDF.yaml("!!float \".inf\""), [])

    assert {:error, %Error{reason: :unsupported_float}} = YAML.parse(MiniASDF.yaml(".nan"), [])

    assert {:error, %Error{reason: :invalid_scalar}} =
             YAML.parse(MiniASDF.yaml("!!int \"nope\""), [])

    assert {:error, %Error{reason: :invalid_scalar}} =
             YAML.parse(MiniASDF.yaml("!!float \"nope\""), [])

    assert {:error, %Error{reason: :invalid_scalar}} =
             YAML.parse(MiniASDF.yaml("!!bool \"maybe\""), [])

    assert {:error, %Error{reason: :invalid_scalar}} =
             YAML.parse(MiniASDF.yaml("!!binary \"%%%\""), [])

    assert {:error, %Error{reason: :duplicate_anchor}} =
             YAML.parse(MiniASDF.yaml("a: &a 1\nb: &a 2"), [])

    assert {:error, %Error{reason: :unknown_anchor}} =
             YAML.parse(MiniASDF.yaml("a: *missing"), [])

    assert {:error, %Error{reason: :too_many_nodes}} =
             YAML.parse(MiniASDF.yaml("[1, 2, 3]"), limits: [max_nodes: 1])

    assert {:error, %Error{reason: :unsupported_yaml_version}} =
             YAML.parse("%YAML 1.2\n---\n1\n...\n", [])

    assert {:error, %Error{reason: :empty_tree}} = YAML.parse("%YAML 1.1\n", [])
  end

  test "ndarray mappings that break the core rules" do
    assert {:error, %Error{reason: :invalid_ndarray}} =
             MiniASDF.open("data: !core/ndarray-1.0.0\n  source: 0\n  data: [1]\n")

    assert {:error, %Error{reason: :invalid_ndarray}} =
             MiniASDF.open("data: !core/ndarray-1.0.0\n  datatype: int32\n")

    assert {:error, %Error{reason: :invalid_ndarray}} =
             MiniASDF.open("data: !core/ndarray-1.0.0 1\n")

    assert {:error, %Error{reason: :invalid_ndarray}} =
             MiniASDF.open(ndarray_yaml(source: 3, datatype: "int32", shape: "[1]"))

    assert {:error, %Error{reason: :invalid_ndarray}} =
             MiniASDF.open(inline_fields(datatype: "nope"))

    assert {:error, %Error{reason: :invalid_ndarray}} =
             MiniASDF.open(inline_fields(byteorder: "middle"))

    assert {:error, %Error{reason: :invalid_ndarray}} =
             MiniASDF.open(inline_fields(shape: "nope"))

    assert {:error, %Error{reason: :invalid_ndarray}} = open_block("  strides: 1\n")
    assert {:error, %Error{reason: :invalid_ndarray}} = open_block("  strides: [1.5]\n")
    assert {:error, %Error{reason: :invalid_ndarray}} = open_block("  offset: -1\n")

    assert {:error, %Error{reason: :invalid_ndarray}} =
             MiniASDF.open("data: !core/ndarray-1.0.0\n  data: [1]\n  datatype:\n    - name: a\n")
  end

  test "array views reject external data, rank 0, ucs4, and a bad bool" do
    external = %Array{
      datatype: {:int, 8, :signed},
      shape: [1],
      byteorder: :little,
      source: {:external, "data.bin"},
      offset: 0,
      strides: nil,
      inline: nil,
      block: nil,
      io: nil
    }

    assert {:error, %Error{reason: :external_disabled}} = Array.to_list(external)
    assert {:error, %Error{reason: :external_disabled}} = Array.stream(external)
    assert {:error, %Error{reason: :external_disabled}} = Array.slice(external, [0])

    assert {:error, %Error{reason: :invalid_ndarray}} =
             Array.stream(%{external | source: {:block, 0}, shape: []})

    assert {:error, %Error{reason: :invalid_ndarray}} =
             Array.to_list(%{external | datatype: :inferred, source: {:block, 0}, shape: [1]})

    assert {:error, %Error{reason: :invalid_ndarray}} =
             Array.to_list(%{external | datatype: {:ucs4, 1}, source: {:block, 0}, shape: [1]})

    assert {:error, %Error{reason: :invalid_ndarray}} = Array.parse_datatype("nope")

    assert {:error, %Error{reason: :invalid_ndarray}} =
             Array.parse_datatype([%{"name" => "a"}])

    file = bool_file(<<2>>)
    assert {:ok, handle} = ASDF.open({:binary, file})
    assert {:ok, array} = ASDF.read(handle, ["data"])
    assert {:error, %Error{reason: :invalid_ndarray}} = Array.to_list(array)
    assert {:ok, stream} = ASDF.stream(handle, ["data"])
    assert_raise Error, ~r/bool8/, fn -> Enum.to_list(stream) end
    ASDF.close(handle)
  end

  test "slices and extents that the view refuses" do
    payload =
      <<1::little-signed-32, 2::little-signed-32, 3::little-signed-32, 4::little-signed-32>>

    file = block_file(payload, "int32", [2, 2])
    assert {:ok, handle} = ASDF.open({:binary, file})
    assert {:ok, array} = ASDF.read(handle, ["data"])
    assert {:error, %Error{reason: :invalid_ndarray}} = Array.slice(array, [0])
    assert {:error, %Error{reason: :invalid_ndarray}} = Array.slice(array, [9, 0])
    ASDF.close(handle)

    short = block_file(<<1::little-signed-32>>, "int32", [4])
    assert {:ok, handle} = ASDF.open({:binary, short})
    assert {:ok, array} = ASDF.read(handle, ["data"])
    assert {:error, %Error{reason: :invalid_ndarray}} = Array.to_list(array)
    ASDF.close(handle)
  end

  test "paths that do not stay inside the tree" do
    assert {:ok, handle} = MiniASDF.open("items: [1, 2]\n")
    assert {:error, %Error{reason: :bad_path}} = ASDF.read(handle, ["missing"])
    assert {:error, %Error{reason: :bad_path}} = ASDF.read(handle, ["items", 5])
    assert {:error, %Error{reason: :bad_path}} = ASDF.read(handle, ["items", "nope"])
    ASDF.close(handle)
  end

  test "writer rejects values it cannot encode" do
    assert {:error, %Error{reason: :unsupported_write}} = ASDF.write(:binary, self())
    assert {:error, %Error{reason: :invalid_key}} = ASDF.write(:binary, %{1 => 2})

    assert {:error, %Error{reason: :unsupported_write}} =
             ASDF.write(:binary, %{"n" => inline_array({:int, 8, :signed}, [1000])})

    assert {:error, %Error{reason: :unsupported_write}} =
             ASDF.write(:binary, %{"n" => inline_array(:bool, [2])})

    assert {:ok, _} = ASDF.write(:binary, %{"n" => inline_array({:int, 8, :signed}, [7])})
    assert {:ok, _} = ASDF.write(:binary, %{"n" => inline_array({:ascii, 2}, ["ab"])})

    root = System.tmp_dir!()

    assert {:error, %Error{reason: :external_disabled}} =
             ASDF.write(:binary, %{"n" => external_array("data.bin")}, allow_external: true)

    assert {:error, %Error{reason: :external_disabled}} =
             ASDF.write(:binary, %{"n" => external_array("/tmp/data.bin")},
               allow_external: true,
               external_root: root
             )

    assert {:error, %Error{reason: :external_disabled}} =
             ASDF.write(:binary, %{"n" => external_array("~/data.bin")},
               allow_external: true,
               external_root: root
             )
  end

  test "block headers for unknown compression, caps, and trailing junk" do
    tree = MiniASDF.document()

    assert {:error, %Error{reason: :unknown_compression}} =
             ASDF.open({:binary, tree <> raw_block("qqqq")})

    assert {:error, %Error{reason: :invalid_block}} =
             ASDF.open({:binary, tree <> <<0xD3, "BLK", 8::16, 0::64>>})

    assert {:error, %Error{reason: :truncated_block}} =
             ASDF.open({:binary, tree <> <<0xD3, "BLK">>})

    one = Block.encode(used_size: 0, allocated_size: 0, data_size: 0)

    assert {:error, %Error{reason: :too_many_blocks}} =
             ASDF.open({:binary, tree <> one <> one}, limits: [max_blocks: 1])

    assert {:error, %Error{reason: :invalid_block}} = ASDF.open({:binary, tree <> one <> "TRAIL"})

    garbage = "nope"
    bad_zlib = Block.encode(used_size: 4, data_size: 4, compression: :zlib, allocated_size: 4)
    assert {:ok, handle} = ASDF.open({:binary, tree <> bad_zlib <> garbage})
    assert {:ok, [%{compression: :zlib}]} = ASDF.blocks(handle)
    ASDF.close(handle)

    raw = :zlib.compress(<<1, 2, 3, 4>>)

    mismatch =
      Block.encode(
        used_size: byte_size(raw),
        data_size: 2,
        compression: :zlib,
        allocated_size: byte_size(raw)
      )

    file = ndarray_block(mismatch <> raw, "uint8", [4])
    assert {:ok, handle} = ASDF.open({:binary, file})
    assert {:ok, array} = ASDF.read(handle, ["data"])
    assert {:error, %Error{reason: :invalid_block}} = Array.to_list(array)
    ASDF.close(handle)

    inflated = "xxxx"

    bomb =
      Block.encode(
        used_size: 0,
        data_size: 50,
        compression: :zlib,
        allocated_size: 0,
        streamed: true
      )

    assert {:error, %Error{reason: :decompression_bomb}} =
             ASDF.open({:binary, tree <> bomb <> inflated}, limits: [max_block_bytes: 8])

    index = "#ASDF BLOCK INDEX\n%YAML 1.1\n---\nfoo: 1\n...\n"

    assert {:error, %Error{reason: :invalid_block_index}} =
             ASDF.open({:binary, tree <> one <> index})
  end

  test "float16 special values widen" do
    assert Float16.to_float(%Float16{bits: 0x0000}) == 0.0
    assert Float16.to_float(%Float16{bits: 0x8000}) == 0.0
    assert Float16.to_float(%Float16{bits: 0x0001}) > 0
    assert_raise Error, ~r/infinity/, fn -> Float16.to_float(%Float16{bits: 0x7C00}) end
    assert_raise Error, ~r/NaN/, fn -> Float16.to_float(%Float16{bits: 0x7E00}) end
  end

  defp ndarray_yaml(opts) do
    source = Keyword.get(opts, :source, 0)

    """
    data: !core/ndarray-1.0.0
      source: #{source}
      datatype: #{Keyword.get(opts, :datatype, "int32")}
      byteorder: little
      shape: #{Keyword.get(opts, :shape, "[1]")}
    """
  end

  defp open_block(extra) do
    payload = <<1>>
    header = Block.encode(used_size: 1, data_size: 1, allocated_size: 1)

    body = """
    data: !core/ndarray-1.0.0
      source: 0
      datatype: uint8
      byteorder: little
      shape: [1]
    #{extra}
    """

    ASDF.open({:binary, MiniASDF.document(body) <> header <> payload})
  end

  defp inline_fields(overrides) do
    fields =
      Map.merge(
        %{datatype: "int32", byteorder: "little", shape: "[1]", data: "[1]"},
        Map.new(overrides)
      )

    body = Enum.map_join(fields, "\n", fn {key, value} -> "  #{key}: #{value}" end)
    "data: !core/ndarray-1.0.0\n" <> body <> "\n"
  end

  defp inline_array(datatype, values) do
    %Array{
      datatype: datatype,
      shape: [length(values)],
      byteorder: :little,
      source: :inline,
      offset: 0,
      strides: nil,
      inline: values,
      block: nil,
      io: nil
    }
  end

  defp external_array(uri) do
    %Array{
      datatype: {:int, 8, :unsigned},
      shape: [1],
      byteorder: :little,
      source: {:external, uri},
      offset: 0,
      strides: nil,
      inline: nil,
      block: nil,
      io: nil
    }
  end

  defp bool_file(payload) do
    block_file(payload, "bool8", [byte_size(payload)])
  end

  defp block_file(payload, datatype, shape) do
    header =
      Block.encode(
        used_size: byte_size(payload),
        data_size: byte_size(payload),
        allocated_size: byte_size(payload)
      )

    ndarray_block(header <> payload, datatype, shape)
  end

  defp ndarray_block(block, datatype, shape) do
    shape_text = "[#{Enum.join(shape, ", ")}]"
    MiniASDF.document(ndarray_yaml(datatype: datatype, shape: shape_text)) <> block
  end

  defp raw_block(name) do
    body = <<0::32, name::binary-size(4), 0::64, 0::64, 0::64, 0::128>>
    <<0xD3, "BLK", byte_size(body)::16, body::binary>>
  end
end
