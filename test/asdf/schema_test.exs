defmodule ASDF.SchemaTest do
  use ExUnit.Case, async: false

  alias ASDF.Error
  alias ASDF.Schema.Refs
  alias ASDF.Tagged
  alias ASDF.Warning

  @metadata Path.expand("../../tutorials/fixtures/metadata.asdf", __DIR__)

  defmodule Note do
    defstruct [:text]

    def decode(text) when is_binary(text), do: {:ok, %__MODULE__{text: text}}
  end

  setup do
    on_exit(fn -> ASDF.Registry.unregister() end)
    :ok
  end

  test "vendored core schemas resolve local refs and reject the network" do
    assert length(ASDF.Schema.ids()) == 16
    assert "http://stsci.edu/schemas/asdf/unit/unit-1.0.0" in ASDF.Schema.exclusions()
    assert "http://stsci.edu/schemas/asdf/fits/fits-1.0.0" in ASDF.Schema.exclusions()
    assert :ok = ASDF.Schema.resolve("http://stsci.edu/schemas/asdf/core/software-1.0.0")

    assert {:error, %Error{reason: :cyclic_ref}} =
             ASDF.Schema.resolve("http://stsci.edu/schemas/asdf/core/ndarray-1.0.0")

    assert {:error, %Error{reason: :remote_ref}} =
             Refs.rewrite(
               %{"$ref" => "http://example.com/schema"},
               "http://stsci.edu/schemas/asdf/core/software-1.0.0",
               MapSet.new()
             )
  end

  test "validates the metadata fixture and rejects a software node without a version" do
    assert {:ok, handle} = ASDF.open(@metadata)
    assert {:ok, []} = ASDF.validate(handle)
    ASDF.close(handle)

    assert {:ok, handle} = ASDF.open({:binary, software("name: demo\nversion: '0.1.0'\n")})
    assert {:ok, []} = ASDF.validate(handle)
    ASDF.close(handle)

    assert {:ok, handle} = ASDF.open({:binary, software("name: demo\n")})
    assert {:error, %Error{reason: :schema_mismatch}} = ASDF.validate(handle)
    ASDF.close(handle)
  end

  test "an unknown tag is an error in strict mode and stays tagged" do
    binary = tagged("not-a-core-tag-9.9.9", "value: 1\n")

    assert {:error, %Error{reason: :unresolved_tag}} =
             ASDF.open({:binary, binary}, validate: true)

    assert {:ok, handle} = ASDF.open({:binary, binary}, mode: :permissive, validate: true)
    assert {:ok, info} = ASDF.info(handle)
    assert [%Warning{reason: :unresolved_tag}] = info.warnings

    assert {:ok,
            %Tagged{tag: "tag:stsci.edu:asdf/core/not-a-core-tag-9.9.9", value: %{"value" => 1}}} =
             ASDF.tree(handle)

    ASDF.close(handle)
  end

  test "a registered handler decodes one tag and leaves another tagged" do
    ASDF.Registry.register("tag:stsci.edu:asdf/core/note-1.0.0", __MODULE__.Note)
    binary = tagged("note-1.0.0", "kept\n")

    assert {:ok, handle} = ASDF.open({:binary, binary})
    assert {:ok, %Note{text: "kept"}} = ASDF.tree(handle)
    ASDF.close(handle)

    other = tagged("still-unknown-1.0.0", "plain\n")
    assert {:ok, handle} = ASDF.open({:binary, other})

    assert {:ok, %Tagged{tag: "tag:stsci.edu:asdf/core/still-unknown-1.0.0", value: "plain"}} =
             ASDF.tree(handle)

    ASDF.close(handle)
  end

  test "a tag string does not become an atom" do
    ASDF.YAML.parse("%YAML 1.1\n---\nwarmup: true\n...\n", [])
    before = :erlang.system_info(:atom_count)
    unique = "tag:stsci.edu:asdf/core/unique-#{System.unique_integer([:positive])}"
    binary = file("!<#{unique}> kept\n")

    assert {:ok, handle} = ASDF.open({:binary, binary})
    assert {:ok, %Tagged{tag: ^unique, value: "kept"}} = ASDF.tree(handle)
    assert :erlang.system_info(:atom_count) == before
    assert_raise ArgumentError, fn -> :erlang.binary_to_existing_atom(unique) end
    ASDF.close(handle)
  end

  defp software(body), do: file("!core/software-1.0.0\n" <> indent(body))

  defp tagged(name, body), do: file("!core/#{name}\n" <> indent(body))

  defp file(body) do
    """
    #ASDF 1.0.0
    %YAML 1.1
    %TAG ! tag:stsci.edu:asdf/
    --- #{body}...
    """
  end

  defp indent(body) do
    body
    |> String.trim_trailing()
    |> String.replace("\n", "\n  ")
    |> then(&("  " <> &1 <> "\n"))
  end
end
