defmodule ASDF.HeaderTest do
  # atom_count is VM-wide, so this case does not run beside other tests.
  use ExUnit.Case, async: false
  use ExUnitProperties

  alias ASDF.Error
  alias ASDF.Header
  alias ASDF.Limits

  @fixture Path.expand("../fixtures/header_only.asdf", __DIR__)
  @truncated Path.expand("../fixtures/truncated_header.asdf", __DIR__)

  test "reports the library version" do
    assert ASDF.version() == "0.1.0"
  end

  test "parses the golden header fixture" do
    binary = File.read!(@fixture)

    assert {:ok, header} = Header.parse(binary)
    assert header.format_version == {1, 0, 0}
    assert header.standard_version == {1, 5, 0}
    assert header.comments == ["#ASDF_STANDARD 1.5.0", "# created for the header fixture"]
    assert header.bytes == byte_size(binary)
  end

  test "rejects the truncated header fixture" do
    binary = File.read!(@truncated)

    assert {:error, %Error{reason: :truncated_header, format: :asdf, offset: 0}} =
             Header.parse(binary)
  end

  test "accepts a CR LF header and leaves the tree unconsumed" do
    binary = "#ASDF 1.0.0\r\n# note\r\n%YAML 1.1\n"

    assert {:ok, header} = Header.parse(binary)
    assert header.format_version == {1, 0, 0}
    assert header.standard_version == nil
    assert header.comments == ["# note"]
    assert binary_part(binary, header.bytes, byte_size(binary) - header.bytes) == "%YAML 1.1\n"
  end

  test "accepts a 1.0 patch version and extra spaces" do
    assert {:ok, %{format_version: {1, 0, 3}, bytes: 14}} = Header.parse("#ASDF   1.0.3\n")
  end

  test "rejects a file format this library cannot lay out" do
    assert {:error, %Error{reason: :unsupported_format_version}} = Header.parse("#ASDF 1.1.0\n")
    assert {:error, %Error{reason: :unsupported_format_version}} = Header.parse("#ASDF 2.0.0\n")
  end

  test "rejects inputs that are not ASDF headers" do
    for binary <- [
          "",
          "ASDF 1.0.0\n",
          "#asdf 1.0.0\n",
          "#ASDF\n",
          "#ASDF 1.0\n",
          "\n#ASDF 1.0.0\n"
        ] do
      assert {:error, %Error{reason: :not_asdf}} = Header.parse(binary)
    end
  end

  test "rejects a second standard-version comment" do
    binary = "#ASDF 1.0.0\n#ASDF_STANDARD 1.5.0\n#ASDF_STANDARD 1.4.0\n"

    assert {:error, %Error{reason: :duplicate_standard_version}} = Header.parse(binary)
  end

  test "stops before a blank line" do
    binary = "#ASDF 1.0.0\n\n%YAML 1.1\n"
    assert {:ok, %{bytes: 12, comments: []}} = Header.parse(binary)
  end

  test "does not create atoms from comment text" do
    before = :erlang.system_info(:atom_count)
    comment = "# not-an-atom-#{System.unique_integer([:positive])}"
    assert {:ok, _} = Header.parse("#ASDF 1.0.0\n#{comment}\n")
    assert :erlang.system_info(:atom_count) == before
  end

  test "bang variant raises the error struct" do
    assert_raise Error, ~r/does not start with/, fn ->
      Header.parse!("nope\n")
    end
  end

  property "accepts every 1.0 patch header" do
    check all(patch <- integer(0..30)) do
      binary = "#ASDF 1.0.#{patch}\n"
      assert {:ok, %{format_version: {1, 0, ^patch}}} = Header.parse(binary)
    end
  end

  property "rejects binary noise that is not a header" do
    check all(bytes <- binary(max_length: 24), not match?(<<"#ASDF", _::binary>>, bytes)) do
      assert {:error, %Error{reason: reason}} = Header.parse(bytes <> "\n")
      assert reason in [:not_asdf, :truncated_header, :invalid_encoding, :line_too_long]
    end
  end
end

defmodule ASDF.LimitsTest do
  use ExUnit.Case, async: true

  alias ASDF.Error
  alias ASDF.Limits

  test "defaults are positive" do
    limits = Limits.default()
    assert limits.max_tree_bytes > 0
    assert limits.max_block_bytes > limits.max_tree_bytes
    assert limits.max_depth > 1
  end

  test "rejects unknown and non-positive limits" do
    assert {:error, %Error{reason: :unknown_limit}} = Limits.new(nope: 1)
    assert {:error, %Error{reason: :invalid_limit}} = Limits.new(max_depth: 0)
  end

  test "builds a bounded override" do
    assert {:ok, %{max_comment_lines: 2}} = Limits.new(max_comment_lines: 2)
  end
end
