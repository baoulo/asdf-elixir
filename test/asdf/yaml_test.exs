defmodule ASDF.YAMLTest do
  # atom_count is VM-wide, so this case does not run beside other tests.
  use ExUnit.Case, async: false

  alias ASDF.Error
  alias ASDF.Tagged
  alias ASDF.YAML

  test "parses scalars, a nested tag, and an alias" do
    yaml = """
    %YAML 1.1
    %TAG ! tag:stsci.edu:asdf/
    --- !core/asdf-1.1.0
    hello: world
    count: 2
    ok: yes
    missing: ~
    quoted: "yes"
    data: !core/ndarray-1.0.0
      source: 0
      shape: [2, 2]
    anchor: &a {k: 1}
    copy: *a
    ...
    """

    assert {:ok, %Tagged{tag: "tag:stsci.edu:asdf/core/asdf-1.1.0", value: value}, []} =
             YAML.parse(yaml, [])

    assert value["hello"] == "world"
    assert value["count"] == 2
    assert value["ok"] == true
    assert value["missing"] == nil
    assert value["quoted"] == "yes"
    assert value["copy"] == %{"k" => 1}

    assert %Tagged{tag: "tag:stsci.edu:asdf/core/ndarray-1.0.0", value: data} = value["data"]
    assert data["source"] == 0
    assert data["shape"] == [2, 2]
  end

  test "keeps a block anchor and does not create atoms from the tag" do
    Application.ensure_all_started(:yamerl)
    assert {:ok, _, _} = YAML.parse("%YAML 1.1\n---\nwarmup: true\n...\n", [])
    unique = "not-an-atom-#{System.unique_integer([:positive])}"
    before = :erlang.system_info(:atom_count)

    yaml = """
    %YAML 1.1
    ---
    block: &b
      k: 1
    seq: &s
      - 1
      - 2
    plain: &p value
    flow: &f {k: 1}
    custom: !#{unique} hello
    ...
    """

    assert {:ok, tree, []} = YAML.parse(yaml, [])
    assert tree["block"] == %{"k" => 1}
    assert tree["seq"] == [1, 2]
    assert tree["plain"] == "value"
    assert tree["flow"] == %{"k" => 1}
    assert %Tagged{value: "hello"} = tree["custom"]
    assert tree["custom"].tag =~ unique
    assert :erlang.system_info(:atom_count) == before

    assert_raise ArgumentError, fn ->
      :erlang.binary_to_existing_atom(unique)
    end
  end

  test "rejects a float key, a missing directive, and a second document" do
    assert {:error, %Error{reason: :invalid_key}} =
             YAML.parse("%YAML 1.1\n---\n1.5: nope\n...\n", [])

    assert {:error, %Error{reason: :unsupported_yaml_version}} =
             YAML.parse("---\nhello: world\n...\n", [])

    assert {:error, %Error{reason: :multiple_documents}} =
             YAML.parse("%YAML 1.1\n---\na: 1\n...\n---\nb: 2\n...\n", [])
  end

  test "rejects duplicate keys in strict mode and keeps the last in permissive mode" do
    yaml = "%YAML 1.1\n---\na: 1\na: 2\n...\n"
    assert {:error, %Error{reason: :duplicate_key}} = YAML.parse(yaml, mode: :strict)

    assert {:ok, %{"a" => 2}, [warning]} = YAML.parse(yaml, mode: :permissive)
    assert warning.reason == :duplicate_key
  end

  test "rejects alias bombs, deep nesting, and oversized scalars" do
    aliases = Enum.map_join(1..20, ", ", fn _ -> "*a" end)
    yaml = "%YAML 1.1\n---\na: &a 1\nb: [#{aliases}]\n...\n"

    assert {:error, %Error{reason: :too_many_aliases}} =
             YAML.parse(yaml, limits: [max_aliases: 10, max_nodes: 100])

    nested = Enum.reduce(1..6, "0", fn _, acc -> "{k: #{acc}}" end)
    deep = "%YAML 1.1\n---\nroot: #{nested}\n...\n"
    assert {:error, %Error{reason: :max_depth}} = YAML.parse(deep, limits: [max_depth: 3])

    assert {:error, %Error{reason: :scalar_too_large}} =
             YAML.parse("%YAML 1.1\n---\n#{String.duplicate("a", 20)}: 1\n...\n",
               limits: [max_scalar_bytes: 8]
             )
  end

  test "resolves YAML 1.1 integers and does not expand merge keys" do
    yaml = """
    %YAML 1.1
    ---
    hex: 0x10
    octal: 010
    base: &base
      a: 1
    child:
      <<: *base
      b: 2
    ...
    """

    assert {:ok, tree, []} = YAML.parse(yaml, [])
    assert tree["hex"] == 16
    assert tree["octal"] == 8
    assert tree["child"]["<<"] == %{"a" => 1}
    assert tree["child"]["b"] == 2
  end

  test "rejects a UTF-8 BOM" do
    assert {:error, %Error{reason: :invalid_encoding}} =
             YAML.parse(<<0xEF, 0xBB, 0xBF>> <> "%YAML 1.1\n---\n1\n...\n", [])
  end
end
