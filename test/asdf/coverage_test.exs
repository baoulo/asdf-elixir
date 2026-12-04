defmodule ASDF.CoverageTest do
  use ExUnit.Case, async: true

  alias ASDF.Array
  alias ASDF.Block
  alias ASDF.Complex
  alias ASDF.Error
  alias ASDF.Float16
  alias ASDF.Float32
  alias ASDF.Header
  alias ASDF.Limits
  alias ASDF.Registry
  alias ASDF.Schema
  alias ASDF.Source
  alias ASDF.Tagged
  alias ASDF.Test.MiniASDF
  alias ASDF.YAML

  @int32 Path.expand("../fixtures/int32_block.asdf", __DIR__)

  test "bang accessors and a path write return the unwrapped value" do
    bytes = ASDF.write!(:binary, %{"n" => 1, "items" => [1]})
    handle = ASDF.open!({:binary, bytes})
    assert %{"n" => 1, "items" => [1]} = ASDF.tree!(handle).value
    assert %{"n" => 1, "items" => [1]} = ASDF.metadata!(handle).value
    assert ASDF.blocks!(handle) == []
    assert 1 = ASDF.read!(handle, ["n"])
    assert {:ok, _} = ASDF.validate(handle)
    ASDF.close!(handle)

    path = Path.join(System.tmp_dir!(), "asdf-cov-#{System.unique_integer([:positive])}.asdf")
    on_exit(fn -> File.rm(path) end)
    assert :ok = ASDF.write!(path, %{"ok" => true})
  end

  test "header edges and limit constructors" do
    assert %Header{format_version: {1, 0, 0}} = Header.parse!("#ASDF 1.0.0\n")
    assert %Limits{} = Limits.new!()
    assert {:ok, %Limits{}} = Limits.new()

    assert {:error, %Error{reason: :line_too_long}} =
             Header.parse("#ASDF 1.0.0\n", limits: [max_header_line_bytes: 8])

    assert {:error, %Error{reason: :invalid_limit}} = Header.parse("#ASDF 1.0.0\n", limits: 1)
    assert {:ok, _} = Header.parse("#ASDF 1.0.0\n#ASDF_STANDARD nope\n")
    assert {:error, %Error{reason: :invalid_encoding}} = Header.parse("#ASDF \xFF\n")
  end

  test "a file read at the end returns an empty binary" do
    path = Path.join(System.tmp_dir!(), "asdf-eof-#{System.unique_integer([:positive])}.bin")
    File.write!(path, "ab")
    on_exit(fn -> File.rm(path) end)
    assert {:ok, source} = Source.open(path)
    assert {:ok, <<>>} = Source.pread(source, 2, 4)
    Source.close(source)
  end

  test "tree search limits, magic, and unexpected bytes" do
    assert {:error, %Error{reason: :tree_too_large}} =
             ASDF.open({:binary, MiniASDF.document("hello: world\n")},
               limits: [max_tree_bytes: 8]
             )

    assert {:error, %Error{reason: :unexpected_content}} =
             ASDF.open({:binary, "#ASDF 1.0.0\nHELLO\n"})

    magic = <<0xD3, "BLK", 0, 32, 0::32, 0::32, 0::64, 0::64, 0::64>>
    assert {:ok, handle} = ASDF.open({:binary, "#ASDF 1.0.0\n" <> magic})
    ASDF.close(handle)
  end

  test "yaml success tags and a plain non-finite scalar" do
    assert {:ok, true, []} = YAML.parse(MiniASDF.yaml("!!bool \"yes\""), [])
    assert {:ok, 1.5, []} = YAML.parse(MiniASDF.yaml("!!float \"1.5\""), [])
    assert {:ok, 100.0, []} = YAML.parse(MiniASDF.yaml("!!float \"1e2\""), [])
    assert {:ok, <<97>>, []} = YAML.parse(MiniASDF.yaml("!!binary \"YQ==\""), [])
    assert {:ok, nil, []} = YAML.parse(MiniASDF.yaml("!!null \"~\""), [])
    assert {:ok, -16, []} = YAML.parse(MiniASDF.yaml("!!int \"-0x10\""), [])
    assert {:error, %Error{reason: :unsupported_float}} = YAML.parse(MiniASDF.yaml(".inf"), [])
    assert {:ok, "", []} = YAML.parse("%YAML 1.1\n---\n...\n", [])
  end

  test "ndarray lists, offsets, and schema edges" do
    body = """
    data: !core/ndarray-1.0.0
      - [1, 2]
      - [3, 4]
    """

    assert {:ok, handle} = MiniASDF.open(body)
    assert {:ok, %Array{shape: [2, 2], inline: [[1, 2], [3, 4]]}} = ASDF.read(handle, ["data"])
    ASDF.close(handle)

    assert {:error, %Error{reason: :invalid_ndarray}} = open_uint8_shape("[1, -1]")
    assert {:ok, _} = open_uint8("  offset: 0\n")

    assert {:error, %Error{reason: :unresolved_tag}} = Schema.resolve("http://example.test/nope")

    assert {:ok, [%{reason: :cyclic_ref} | _]} =
             Schema.validate_tree(open_uint8_handle(), :strict)
  end

  test "array decode paths that the fixtures skipped" do
    assert {:ok, {:ucs4, 2}} = Array.parse_datatype(["ucs4", 2])

    assert {:ok, handle} = MiniASDF.open(inline_matrix())
    assert {:ok, array} = ASDF.read(handle, ["data"])
    assert {:ok, [1, 2]} = Array.slice(array, [0])
    assert {:ok, stream} = ASDF.stream(handle, ["data"])
    assert [[1, 2], [3, 4]] = Enum.to_list(stream)
    ASDF.close(handle)

    assert {:ok, []} = Array.to_list(zero_row())

    file =
      block_file(
        <<0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 240, 63>>,
        "complex128",
        [1],
        "little"
      )

    assert {:ok, handle} = ASDF.open({:binary, file})
    assert {:ok, array} = ASDF.read(handle, ["data"])
    assert {:ok, [%Complex{real: +0.0, imag: 1.0}]} = Array.to_list(array)
    assert {:ok, [%Complex{real: +0.0, imag: 1.0}]} = Array.to_list(array, widen: true)
    ASDF.close(handle)

    big = block_file(<<0, 1>>, "int16", [1], "big")
    assert {:ok, handle} = ASDF.open({:binary, big})
    assert {:ok, array} = ASDF.read(handle, ["data"])
    assert {:ok, [1]} = Array.to_list(array)
    ASDF.close(handle)

    half = block_file(<<0x3C, 0x00>>, "float16", [1], "little")
    assert {:ok, handle} = ASDF.open({:binary, half})
    assert {:ok, array} = ASDF.read(handle, ["data"])
    assert {:ok, [%Float16{bits: 0x003C}]} = Array.to_list(array)
    assert {:ok, [value]} = Array.to_list(array, widen: true)
    assert value > 0
    ASDF.close(handle)
  end

  test "writer encodes the scalar and array forms the round trip skipped" do
    assert {:ok, bytes} =
             ASDF.write(:binary, %Tagged{
               tag: "tag:stsci.edu:asdf/core/asdf-1.1.0",
               value: %{"a" => 1.5, "b" => 1.0e20, "c" => 2.0, "items" => [%{"k" => 1}]}
             })

    assert {:ok, handle} = ASDF.open({:binary, bytes})
    assert {:ok, %{"a" => 1.5, "b" => 1.0e20, "c" => 2.0}} = ASDF.read(handle, []) |> drop_items()
    ASDF.close(handle)

    assert {:ok, _} = ASDF.write(:binary, %{"f" => %Float32{bits: 0x3F800000}})
    assert {:ok, _} = ASDF.write(:binary, %{"f" => %Float16{bits: 0x3C00}})

    assert {:ok, _} =
             ASDF.write(:binary, %{
               "flags" => inline(:bool, [true, false]),
               "counts" => inline({:int, 8, :unsigned}, [1], :big),
               "wide" => inline({:float, 64}, [1.0], :big),
               "half" => %{
                 inline({:float, 16}, [%Float16{bits: 1}], :little)
                 | byteorder: :little
               },
               "grid" => inline_inferred([[1, 2], [3, 4]])
             })

    assert {:ok, handle} = ASDF.open(@int32)
    assert {:ok, tree} = ASDF.tree(handle)
    assert {:ok, _} = ASDF.write(:binary, tree)
    ASDF.close(handle)
  end

  test "block padding, a short header, a streamed cap, and a bad inflate" do
    tree = MiniASDF.document()
    empty = Block.encode(used_size: 0, allocated_size: 0, data_size: 0)
    assert {:ok, handle} = ASDF.open({:binary, tree <> empty <> <<0, 0, 0, 0>>})
    ASDF.close(handle)

    short = <<0xD3, "BLK", 32::16, 0::32, 0::32, 0::64, 0::64, 0::64>>
    assert {:ok, handle} = ASDF.open({:binary, tree <> short})
    assert {:ok, [%{checksum: nil}]} = ASDF.blocks(handle)
    ASDF.close(handle)

    assert {:error, %Error{reason: :invalid_block}} =
             ASDF.open(
               {:binary, tree <> Block.encode(used_size: 4, allocated_size: 1, data_size: 4)}
             )

    streamed = Block.encode(used_size: 0, data_size: 1, streamed: true, allocated_size: 0)
    payload = :binary.copy(<<1>>, 20)

    assert {:error, %Error{reason: :decompression_bomb}} =
             ASDF.open({:binary, tree <> streamed <> payload}, limits: [max_block_bytes: 8])

    bad = Block.encode(used_size: 4, data_size: 4, compression: :zlib, allocated_size: 4)
    file = uint8_file(bad <> "nope", 4)
    assert {:ok, handle} = ASDF.open({:binary, file})
    assert {:ok, array} = ASDF.read(handle, ["data"])
    assert {:error, %Error{reason: :invalid_block}} = Array.to_list(array)
    ASDF.close(handle)
  end

  test "reader rejects a stream of a scalar and a closed handle" do
    assert {:ok, handle} = MiniASDF.open("hello: world\n")
    assert {:error, %Error{reason: :not_an_array}} = ASDF.stream(handle, ["hello"])
    assert {:error, %Error{reason: :bad_path}} = ASDF.read(handle, ["hello", "x"])
    ASDF.close(handle)
    assert {:error, %Error{reason: :closed}} = ASDF.stream(handle, ["hello"])
    assert {:ok, _} = ASDF.open({:binary, MiniASDF.document()}, limits: Limits.default())
  end

  test "unregister removes one handler" do
    tag = "tag:example:coverage-#{System.unique_integer([:positive])}"
    on_exit(fn -> Registry.unregister(tag) end)
    assert :ok = Registry.register(tag, ASDF.CoverageNote)
    assert :ok = Registry.unregister(tag)
    assert :error = Registry.fetch(tag)
  end

  defp drop_items({:ok, %Tagged{value: value}}), do: {:ok, Map.delete(value, "items")}

  defp inline_matrix do
    """
    data: !core/ndarray-1.0.0
      datatype: int32
      byteorder: little
      shape: [2, 2]
      data:
        - [1, 2]
        - [3, 4]
    """
  end

  defp zero_row do
    %Array{
      datatype: {:int, 8, :signed},
      shape: [0, 2],
      byteorder: :little,
      source: {:block, 0},
      offset: 0,
      strides: [2, 1],
      inline: nil,
      block: %Block{
        compression: :none,
        checksum: nil,
        data_size: 0,
        used_size: 0,
        payload_offset: 0,
        allocated_size: 0,
        streamed: false
      },
      io: elem(Source.open({:binary, <<>>}), 1)
    }
  end

  defp inline(datatype, values, order \\ :little) do
    %Array{
      datatype: datatype,
      shape: [length(values)],
      byteorder: order,
      source: :inline,
      offset: 0,
      strides: nil,
      inline: values,
      block: nil,
      io: nil
    }
  end

  defp inline_inferred(data) do
    %Array{
      datatype: :inferred,
      shape: [length(data), length(hd(data))],
      byteorder: :not_applicable,
      source: :inline,
      offset: 0,
      strides: nil,
      inline: data,
      block: nil,
      io: nil
    }
  end

  defp open_uint8_shape(shape) do
    body = """
    data: !core/ndarray-1.0.0
      source: 0
      datatype: uint8
      byteorder: little
      shape: #{shape}
      offset: 0
    """

    block = Block.encode(used_size: 1, data_size: 1, allocated_size: 1) <> <<1>>
    ASDF.open({:binary, MiniASDF.document(body) <> block})
  end

  defp open_uint8(extra) do
    ASDF.open(
      {:binary,
       uint8_file(Block.encode(used_size: 1, data_size: 1, allocated_size: 1) <> <<1>>, 1, extra)}
    )
  end

  defp open_uint8_handle do
    {:ok, handle} = open_uint8("")
    tree = ASDF.tree!(handle)
    ASDF.close(handle)
    tree
  end

  defp block_file(payload, datatype, shape, order) do
    header =
      Block.encode(
        used_size: byte_size(payload),
        data_size: byte_size(payload),
        allocated_size: byte_size(payload)
      )

    shape_text = "[#{Enum.join(shape, ", ")}]"

    body = """
    data: !core/ndarray-1.0.0
      source: 0
      datatype: #{datatype}
      byteorder: #{order}
      shape: #{shape_text}
    """

    MiniASDF.document(body) <> header <> payload
  end

  defp uint8_file(block, count, extra \\ "") do
    body = """
    data: !core/ndarray-1.0.0
      source: 0
      datatype: uint8
      byteorder: little
      shape: [#{count}]
    #{extra}
    """

    MiniASDF.document(body) <> block
  end
end

defmodule ASDF.CoverageNote do
  @moduledoc false
  def decode(value), do: {:ok, value}
end

defmodule ASDF.ToolingCoverageTest do
  use ExUnit.Case, async: false

  alias ExUnit.CaptureIO
  alias Mix.Error, as: MixError
  alias Mix.Tasks.Asdf.Inspect
  alias Mix.Tasks.Tutorials.Check

  @probe Path.expand("../../tutorials/_coverage_probe.md", __DIR__)

  test "inspect reports a scalar tree and rejects a bad invocation" do
    assert_raise MixError, ~r/usage/, fn -> Inspect.run([]) end

    path = Path.join(System.tmp_dir!(), "asdf-inspect-#{System.unique_integer([:positive])}.asdf")
    File.write!(path, "#ASDF 1.0.0\n%YAML 1.1\n---\n1\n...\n")
    on_exit(fn -> File.rm(path) end)

    output = CaptureIO.capture_io(fn -> Inspect.run([path]) end)
    assert output =~ "standard unknown"
    assert output =~ "keys []"

    assert_raise MixError, fn -> Inspect.run(["/no/such/asdf-file"]) end
  end

  test "tutorial check accepts the series and rejects a broken draft" do
    stdout = CaptureIO.capture_io(fn -> Check.run([]) end)
    assert stdout =~ "tutorials.check:"

    on_exit(fn -> File.rm(@probe) end)

    File.write!(@probe, """
    ---
    status: draft
    ---

    [missing](no-such-article.md)
    [web](https://example.com)
    [hash](#local)
    [blank]()

    placeholder: still here

    ```
    leftover
    """)

    stderr =
      CaptureIO.capture_io(:stderr, fn ->
        assert_raise MixError, ~r/tutorial problem/, fn -> Check.run([]) end
      end)

    assert stderr =~ "odd number of code fences"
    assert stderr =~ "missing relative link"
    assert stderr =~ "placeholder:"
  end
end
