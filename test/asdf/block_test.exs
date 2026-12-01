defmodule ASDF.BlockTest do
  use ExUnit.Case, async: true

  alias ASDF.Array
  alias ASDF.Block
  alias ASDF.Complex
  alias ASDF.Error
  alias ASDF.Float16
  alias ASDF.Float32
  alias ASDF.Warning

  test "the committed block fixtures open as a success and a truncation" do
    good = Path.expand("../fixtures/int32_block.asdf", __DIR__)
    bad = Path.expand("../fixtures/truncated_block.asdf", __DIR__)

    assert {:ok, handle} = ASDF.open(good)
    assert {:ok, array} = ASDF.read(handle, ["data"])
    assert {:ok, [1, 2, 3]} = Array.to_list(array)
    ASDF.close(handle)

    assert {:error, %Error{reason: :truncated_block}} = ASDF.open(bad)
  end

  test "reads a little-endian int32 block and its index" do
    binary = sample_file()
    assert {:ok, handle} = ASDF.open({:binary, binary})
    assert {:ok, info} = ASDF.info(handle)
    assert info.blocks_scanned
    assert info.block_count == 1
    assert info.warnings == []

    assert {:ok, [block]} = ASDF.blocks(handle)
    assert block.compression == :none
    assert block.used_size == 12
    assert block.checksum != nil

    assert {:ok, %Array{shape: [3], byteorder: :little, source: {:block, 0}} = array} =
             ASDF.read(handle, ["data"])

    assert {:ok, [1, 2, 3]} = Array.to_list(array)
    assert {:ok, [2, 3]} = Array.slice(array, [1..2])
    assert [1, 2, 3] = ASDF.stream!(handle, ["data"]) |> Enum.to_list()
    assert :ok = ASDF.close(handle)
  end

  test "a truncated block is an error and a bad index is mode-dependent" do
    truncated = header_and_tree() <> <<0xD3, "BLK", 0, 48, 0, 0>>
    assert {:error, %Error{reason: :truncated_block}} = ASDF.open({:binary, truncated})

    assert {:error, %Error{reason: :invalid_block_index}} = ASDF.open({:binary, bad_index_file()})

    assert {:ok, handle} = ASDF.open({:binary, bad_index_file()}, mode: :permissive)
    assert {:ok, info} = ASDF.info(handle)
    assert [%Warning{reason: :invalid_block_index}] = info.warnings
    assert {:ok, [block]} = ASDF.blocks(handle)
    assert block.used_size == 4
    ASDF.close(handle)
  end

  test "checksum mismatch fails when the payload is read" do
    payload = <<9, 0, 0, 0>>
    wrong = :crypto.hash(:md5, "nope")

    binary =
      ndarray_file(payload, datatype: "uint8", byteorder: "little", shape: [4], checksum: wrong)

    assert {:ok, handle} = ASDF.open({:binary, binary})
    assert {:ok, array} = ASDF.read(handle, ["data"])
    assert {:error, %Error{reason: :checksum_mismatch}} = Array.to_list(array)
    ASDF.close(handle)
  end

  test "rejects a zlib data_size above the cap before inflate" do
    used = :zlib.compress(<<1, 2, 3, 4>>)

    binary =
      ndarray_file(used,
        datatype: "uint8",
        byteorder: "little",
        shape: [4],
        compression: :zlib,
        data_size: 50,
        checksum: :skip
      )

    assert {:error, %Error{reason: :decompression_bomb}} =
             ASDF.open({:binary, binary}, limits: [max_block_bytes: 16])
  end

  test "inflates a zlib block up to data_size" do
    raw = <<1, 2, 3, 4>>
    used = :zlib.compress(raw)

    binary =
      ndarray_file(used,
        datatype: "uint8",
        byteorder: "little",
        shape: [4],
        compression: :zlib,
        data_size: 4,
        checksum: :crypto.hash(:md5, used)
      )

    assert {:ok, handle} = ASDF.open({:binary, binary})
    assert {:ok, array} = ASDF.read(handle, ["data"])
    assert {:ok, [1, 2, 3, 4]} = Array.to_list(array)
    ASDF.close(handle)
  end

  test "keeps float32 and float16 as bit containers" do
    payload = <<0x3F800000::unsigned-big-32, 0x3C00::unsigned-big-16>>
    float32 = binary_part(payload, 0, 4)

    file =
      ndarray_file(float32,
        datatype: "float32",
        byteorder: "big",
        shape: [1],
        checksum: :crypto.hash(:md5, float32)
      )

    assert {:ok, handle} = ASDF.open({:binary, file})
    assert {:ok, array} = ASDF.read(handle, ["data"])
    assert {:ok, [%Float32{bits: 0x3F800000}]} = Array.to_list(array)
    assert {:ok, [1.0]} = Array.to_list(array, widen: true)
    ASDF.close(handle)

    half = binary_part(payload, 4, 2)

    half_file =
      ndarray_file(half,
        datatype: "float16",
        byteorder: "big",
        shape: [1],
        checksum: :crypto.hash(:md5, half)
      )

    assert {:ok, handle} = ASDF.open({:binary, half_file})
    assert {:ok, array} = ASDF.read(handle, ["data"])
    assert {:ok, [%Float16{bits: 0x3C00}]} = Array.to_list(array)
    assert {:ok, [1.0]} = Array.to_list(array, widen: true)
    ASDF.close(handle)
  end

  test "decodes complex, bool, ascii, and one structured field" do
    real = <<0x3F800000::unsigned-little-32>>
    imag = <<0x40000000::unsigned-little-32>>
    pair = real <> imag

    file =
      ndarray_file(pair,
        datatype: "complex64",
        byteorder: "little",
        shape: [1],
        checksum: :crypto.hash(:md5, pair)
      )

    assert {:ok, handle} = ASDF.open({:binary, file})
    assert {:ok, array} = ASDF.read(handle, ["data"])

    assert {:ok, [%Complex{real: %Float32{bits: 0x3F800000}, imag: %Float32{bits: 0x40000000}}]} =
             Array.to_list(array)

    ASDF.close(handle)

    flags = <<1, 0>>

    bools =
      ndarray_file(flags,
        datatype: "bool8",
        byteorder: "big",
        shape: [2],
        checksum: :crypto.hash(:md5, flags)
      )

    assert {:ok, handle} = ASDF.open({:binary, bools})
    assert {:ok, array} = ASDF.read(handle, ["data"])
    assert {:ok, [true, false]} = Array.to_list(array)
    ASDF.close(handle)
  end

  test "does not open an external ndarray uri" do
    tree = """
    #ASDF 1.0.0
    %YAML 1.1
    %TAG ! tag:stsci.edu:asdf/
    --- !core/asdf-1.1.0
    data: !core/ndarray-1.0.0
      source: external.dat
      datatype: int32
      byteorder: little
      shape: [1]
    ...
    """

    assert {:ok, handle} = ASDF.open({:binary, tree})

    assert {:ok, %Array{source: {:external, "external.dat"}} = array} =
             ASDF.read(handle, ["data"])

    assert {:error, %Error{reason: :external_disabled}} = Array.to_list(array)
    ASDF.close(handle)
  end

  test "decodes ascii and a one-field record" do
    text = <<"ab", 0, 0>>

    file =
      ndarray_file(text,
        datatype: "[ascii, 4]",
        byteorder: "big",
        shape: [1],
        checksum: :crypto.hash(:md5, text)
      )

    assert {:ok, handle} = ASDF.open({:binary, file})
    assert {:ok, array} = ASDF.read(handle, ["data"])
    assert {:ok, [<<"ab", 0, 0>>]} = Array.to_list(array)
    ASDF.close(handle)

    record = <<7>>
    tree = record_tree()
    header = Block.encode(used_size: 1, checksum: :crypto.hash(:md5, record))
    binary = tree <> header <> record <> index_yaml([byte_size(tree)])

    assert {:ok, handle} = ASDF.open({:binary, binary})
    assert {:ok, array} = ASDF.read(handle, ["data"])
    assert {:ok, [%{"count" => 7}]} = Array.to_list(array)
    ASDF.close(handle)
  end

  test "a streamed block runs to EOF and is not followed by an index" do
    payload = <<1, 2, 3, 4>>
    tree = header_and_tree("uint8", "little", [4])
    header = Block.encode(streamed: true, used_size: 0, allocated_size: 0, data_size: 4)
    binary = tree <> header <> payload

    assert {:ok, handle} = ASDF.open({:binary, binary})
    assert {:ok, [block]} = ASDF.blocks(handle)
    assert block.streamed
    assert block.used_size == 4
    assert {:ok, array} = ASDF.read(handle, ["data"])
    assert {:ok, [1, 2, 3, 4]} = Array.to_list(array)
    ASDF.close(handle)
  end

  test "reads non-negative strides from the bounding bytes" do
    payload = <<1, 3, 2, 4>>

    file =
      ndarray_file(payload,
        datatype: "uint8",
        byteorder: "little",
        shape: [2, 2],
        strides: [1, 2],
        checksum: :crypto.hash(:md5, payload)
      )

    assert {:ok, handle} = ASDF.open({:binary, file})
    assert {:ok, array} = ASDF.read(handle, ["data"])
    assert {:ok, [[1, 2], [3, 4]]} = Array.to_list(array)
    ASDF.close(handle)
  end

  test "an empty array has no payload" do
    file =
      ndarray_file(<<>>,
        datatype: "int32",
        byteorder: "little",
        shape: [0],
        checksum: :crypto.hash(:md5, <<>>)
      )

    assert {:ok, handle} = ASDF.open({:binary, file})
    assert {:ok, array} = ASDF.read(handle, ["data"])
    assert {:ok, []} = Array.to_list(array)
    ASDF.close(handle)
  end

  test "stream halt leaves the caller's descriptor open" do
    payload =
      <<1::little-signed-32, 2::little-signed-32, 3::little-signed-32, 4::little-signed-32>>

    file =
      ndarray_file(payload,
        datatype: "int32",
        byteorder: "little",
        shape: [2, 2],
        checksum: :crypto.hash(:md5, payload)
      )

    assert {:ok, handle} = ASDF.open({:binary, file})
    assert {:ok, stream} = ASDF.stream(handle, ["data"])
    assert [[1, 2]] = Enum.take(stream, 1)
    assert {:ok, array} = ASDF.read(handle, ["data"])
    assert {:ok, [[1, 2], [3, 4]]} = Array.to_list(array)
    ASDF.close(handle)
  end

  test "tree and info do not pull a multi-megabyte payload into the process" do
    payload = :binary.copy(<<7>>, 2_000_000)

    file =
      ndarray_file(payload,
        datatype: "uint8",
        byteorder: "little",
        shape: [2_000_000],
        checksum: :skip
      )

    path =
      Path.join(System.tmp_dir!(), "asdf-elixir-block-#{System.unique_integer([:positive])}.asdf")

    File.write!(path, file)
    on_exit(fn -> File.rm(path) end)
    parent = self()

    task =
      Task.async(fn ->
        before = process_binary()
        {:ok, handle} = ASDF.open(path)
        {:ok, info} = ASDF.info(handle)
        {:ok, _tree} = ASDF.tree(handle)
        {:ok, array} = ASDF.read(handle, ["data"])
        loaded = process_binary() - before
        ASDF.close(handle)
        send(parent, {:loaded, loaded, info.block_count, array.source})
      end)

    Task.await(task)
    assert_received {:loaded, loaded, 1, {:block, 0}}
    assert loaded < 500_000
  end

  test "bzp2 is rejected and negative strides are rejected" do
    header = <<0xD3, "BLK", 0, 48, 0, 0, 0, 0, "bzp2", 0::64, 0::64, 0::64, 0::128>>

    assert {:error, %Error{reason: :unsupported_compression}} =
             ASDF.open({:binary, header_and_tree() <> header})

    payload = <<1::little-signed-32, 2::little-signed-32>>

    file =
      ndarray_file(payload,
        datatype: "int32",
        byteorder: "little",
        shape: [2],
        strides: [-4, 0],
        checksum: :crypto.hash(:md5, payload)
      )

    # strides in the YAML are written by ndarray_file only when present.
    assert {:ok, handle} = ASDF.open({:binary, file})
    assert {:ok, array} = ASDF.read(handle, ["data"])
    assert {:error, %Error{reason: :unsupported_stride}} = Array.to_list(array)
    ASDF.close(handle)
  end

  defp record_tree do
    """
    #ASDF 1.0.0
    #ASDF_STANDARD 1.5.0
    %YAML 1.1
    %TAG ! tag:stsci.edu:asdf/
    --- !core/asdf-1.1.0
    data: !core/ndarray-1.0.0
      source: 0
      datatype:
        - name: count
          datatype: uint8
      byteorder: little
      shape: [1]
    ...
    """
  end

  defp sample_file do
    payload = <<1::little-signed-32, 2::little-signed-32, 3::little-signed-32>>

    ndarray_file(payload,
      datatype: "int32",
      byteorder: "little",
      shape: [3],
      checksum: :crypto.hash(:md5, payload)
    )
  end

  defp bad_index_file do
    payload = <<1, 2, 3, 4>>
    tree = header_and_tree("uint8", "little", [4])
    header = Block.encode(used_size: 4, checksum: :crypto.hash(:md5, payload))
    block_at = byte_size(tree)
    index = index_yaml([block_at + 1])
    tree <> header <> payload <> index
  end

  defp ndarray_file(payload, opts) do
    tree =
      header_and_tree(
        Keyword.fetch!(opts, :datatype),
        Keyword.fetch!(opts, :byteorder),
        Keyword.fetch!(opts, :shape),
        Keyword.get(opts, :strides)
      )

    header =
      Block.encode(
        used_size: byte_size(payload),
        data_size: Keyword.get(opts, :data_size, byte_size(payload)),
        compression: Keyword.get(opts, :compression, :none),
        checksum: Keyword.get(opts, :checksum, :skip)
      )

    block_at = byte_size(tree)
    tree <> header <> payload <> index_yaml([block_at])
  end

  defp header_and_tree(datatype \\ "int32", byteorder \\ "little", shape \\ [1], strides \\ nil) do
    stride_line = if strides, do: "  strides: [#{Enum.join(strides, ", ")}]\n", else: ""

    """
    #ASDF 1.0.0
    #ASDF_STANDARD 1.5.0
    %YAML 1.1
    %TAG ! tag:stsci.edu:asdf/
    --- !core/asdf-1.1.0
    data: !core/ndarray-1.0.0
      source: 0
      datatype: #{datatype}
      byteorder: #{byteorder}
      shape: [#{Enum.join(shape, ", ")}]
    #{stride_line}...
    """
  end

  defp index_yaml(offsets) do
    lines = Enum.map_join(offsets, "\n", &"- #{&1}")

    """
    #ASDF BLOCK INDEX
    %YAML 1.1
    ---
    #{lines}
    ...
    """
  end

  defp process_binary do
    {:binary, bins} = Process.info(self(), :binary)

    Enum.reduce(bins, 0, fn
      {_id, size, _refc}, acc -> acc + size
      {_id, size}, acc -> acc + size
    end)
  end
end
