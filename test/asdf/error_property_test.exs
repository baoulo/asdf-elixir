defmodule ASDF.ErrorPropertyTest do
  use ExUnit.Case, async: true
  use ExUnitProperties

  alias ASDF.Array
  alias ASDF.Error
  alias ASDF.Header
  alias ASDF.Test.MiniASDF
  alias ASDF.YAML

  property "scalar trees round-trip through write and open" do
    check all(tree <- scalar_tree(), max_runs: 25) do
      assert {:ok, bytes} = ASDF.write(:binary, tree)
      assert {:ok, handle} = ASDF.open({:binary, bytes})
      assert {:ok, %ASDF.Tagged{value: ^tree}} = ASDF.tree(handle)
      ASDF.close(handle)
    end
  end

  property "int8 packing follows the signed range" do
    check all(value <- integer(-200..200), max_runs: 30) do
      array = %Array{
        datatype: {:int, 8, :signed},
        shape: [1],
        byteorder: :little,
        source: :inline,
        offset: 0,
        strides: nil,
        inline: [value],
        block: nil,
        io: nil
      }

      result = ASDF.write(:binary, %{"n" => array})

      if value in -128..127 do
        assert {:ok, _} = result
      else
        assert {:error, %Error{reason: :unsupported_write}} = result
      end
    end
  end

  property "a byteorder outside big and little is invalid_ndarray" do
    check all(
            order <- string(:alphanumeric, min_length: 1, max_length: 8),
            order not in ["big", "little"],
            max_runs: 20
          ) do
      body = """
      data: !core/ndarray-1.0.0
        datatype: int32
        byteorder: #{order}
        shape: [1]
        data: [1]
      """

      assert {:error, %Error{reason: :invalid_ndarray}} = MiniASDF.open(body)
    end
  end

  property "an unknown datatype name is invalid_ndarray" do
    known =
      ~w(int8 int16 int32 int64 uint8 uint16 uint32 uint64 float16 float32 float64 complex64 complex128 bool8)

    check all(
            name <- string(:alphanumeric, min_length: 1, max_length: 10),
            name not in known,
            max_runs: 20
          ) do
      body = """
      data: !core/ndarray-1.0.0
        datatype: #{name}
        byteorder: little
        shape: [1]
        data: [1]
      """

      assert {:error, %Error{reason: reason}} = MiniASDF.open(body)
      assert reason in [:invalid_ndarray, :yaml_syntax]
    end
  end

  property "explicit !!int text parses or is invalid_scalar" do
    check all(text <- string(:alphanumeric, max_length: 10), max_runs: 25) do
      result = YAML.parse(MiniASDF.yaml("!!int \"#{text}\""), [])

      case result do
        {:ok, value, []} -> assert is_integer(value)
        {:error, %Error{reason: :invalid_scalar}} -> :ok
      end
    end
  end

  property "comment lines obey the header length cap" do
    check all(count <- integer(0..6), max_runs: 15) do
      comments =
        if count == 0 do
          ""
        else
          Enum.map_join(1..count, fn n -> "# c#{n}\n" end)
        end

      binary = "#ASDF 1.0.0\n" <> comments <> "%YAML 1.1\n"
      result = Header.parse(binary, limits: [max_comment_lines: 3])

      if count < 3 do
        assert {:ok, header} = result
        assert length(header.comments) == count
      else
        assert {:error, %Error{reason: :too_many_comments}} = result
      end
    end
  end

  property "a compression name other than none or zlib is an error" do
    check all(name <- binary(length: 4), name not in [<<0, 0, 0, 0>>, "zlib"], max_runs: 20) do
      body = <<0::32, name::binary, 0::64, 0::64, 0::64, 0::128>>
      block = <<0xD3, "BLK", byte_size(body)::16, body::binary>>
      result = ASDF.open({:binary, MiniASDF.document() <> block})
      assert {:error, %Error{reason: reason}} = result

      assert reason in [
               :unknown_compression,
               :unsupported_compression,
               :invalid_block,
               :truncated_block
             ]
    end
  end

  defp scalar_tree do
    key = string(:alphanumeric, min_length: 1, max_length: 6)
    scalar = one_of([integer(-500..500), boolean(), string(:alphanumeric, max_length: 8)])
    list = list_of(integer(-20..20), max_length: 3)

    map_of(key, one_of([scalar, list, constant(%{})]), max_length: 3)
  end
end
