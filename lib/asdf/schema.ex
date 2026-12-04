defmodule ASDF.Schema do
  @moduledoc """
  Vendored core schemas from asdf-standard 1.5.0, commit `daff9d5`.

  The files are YAML Schema draft-01. `tag`, `propertyOrder`, `flowStyle`,
  `style`, and `examples` are removed. What remains is checked with the
  JSON Schema draft-04 vocabulary. The core manifest whose
  `asdf_standard_requirement` is 1.5.0 is `core-1.5.0`. Manifest `core-1.6.0`
  in the same commit requires standard 1.6.0 and is not the conformance
  target. `core-1.7.0` is under `resources/unstable` and is not vendored.

  `ndarray-1.1.0` and `integer-1.1.0` are vendored because this commit
  already contains them and the reader accepts those tags. Their schemas
  reference themselves. `resolve/1` reports `reason: :cyclic_ref` and
  `validate_tree/2` does not treat that as a successful schema check.
  """

  alias ASDF.Array
  alias ASDF.Error
  alias ASDF.Schema.Refs
  alias ASDF.Tagged
  alias ASDF.Warning
  alias ASDF.YAML

  @annotations ~w(tag propertyOrder flowStyle style examples $schema)
  @draft4 "http://json-schema.org/draft-04/schema#"
  @key {__MODULE__, :catalog}

  @doc """
  Returns the ids of the vendored schemas, sorted.

  Each id is an `http://stsci.edu/schemas/asdf/` URI. Does not raise.

  ## Examples

      iex> "http://stsci.edu/schemas/asdf/core/asdf-1.1.0" in ASDF.Schema.ids()
      true
  """
  @spec ids() :: [String.t()]
  def ids, do: catalog().ids |> MapSet.to_list() |> Enum.sort()

  @doc """
  Returns relative refs that pointed outside the vendored set, sorted.

  These are the unit, time, FITS, and WCS refs replaced while the catalog
  was loaded. Does not raise.

  ## Examples

      iex> Enum.any?(ASDF.Schema.exclusions(), &String.contains?(&1, "/unit/"))
      true
  """
  @spec exclusions() :: [String.t()]
  def exclusions, do: catalog().exclusions |> Enum.sort()

  @doc """
  Follows `$ref` in one vendored schema.

  `id` is a schema URI from `ids/0`. Returns `:ok` when every local ref
  stays inside the vendored set and no id is entered twice.

  Returns `{:error, %ASDF.Error{}}`. `reason: :cyclic_ref` means the schema
  references itself, which is true of `ndarray-1.0.0`, `ndarray-1.1.0`,
  `integer-1.0.0`, `integer-1.1.0`, and `datatype-1.0.0`.
  `reason: :unresolved_tag` means `id` is not vendored.
  `reason: :remote_ref` means a ref leaves the set. Does not fetch.
  Does not raise.

  ## Examples

      iex> ASDF.Schema.resolve("http://stsci.edu/schemas/asdf/core/software-1.0.0")
      :ok

      iex> {:error, error} = ASDF.Schema.resolve("http://stsci.edu/schemas/asdf/core/ndarray-1.0.0")
      ...> error.reason
      :cyclic_ref

      iex> {:error, error} = ASDF.Schema.resolve("http://example.test/missing")
      ...> error.reason
      :unresolved_tag
  """
  @spec resolve(String.t()) :: :ok | {:error, Error.t()}
  def resolve(id) when is_binary(id) do
    case Map.fetch(catalog().schemas, id) do
      {:ok, schema} -> Refs.detect(schema, MapSet.new(), &Map.get(catalog().schemas, &1))
      :error -> Error.wrap(reason: :unresolved_tag, message: "no vendored schema #{id}")
    end
  end

  @doc """
  Checks known tags in `tree`.

  `tree` is a YAML value, often an `%ASDF.Tagged{}`. `mode` is `:strict` or
  `:permissive`. Returns `{:ok, warnings}`. Unknown tags are
  `{:error, %ASDF.Error{reason: :unresolved_tag}}` in `:strict` mode and one
  warning in `:permissive` mode. A value that fails its schema is
  `reason: :schema_mismatch`. A cyclic vendored schema is recorded as a
  warning and is not treated as a successful check. The tagged value is not
  replaced. Does not raise.

  ## Examples

      iex> tag = "tag:stsci.edu:asdf/core/software-1.0.0"
      ...> tree = %ASDF.Tagged{tag: tag, value: %{"name" => "demo", "version" => "1"}}
      ...> ASDF.Schema.validate_tree(tree, :strict)
      {:ok, []}

      iex> tree = %ASDF.Tagged{tag: "tag:example:nope", value: 1}
      ...> {:error, error} = ASDF.Schema.validate_tree(tree, :strict)
      ...> error.reason
      :unresolved_tag
  """
  @spec validate_tree(term(), :strict | :permissive) :: {:ok, [Warning.t()]} | {:error, Error.t()}
  def validate_tree(tree, mode) when mode in [:strict, :permissive] do
    case walk(tree, mode, []) do
      {:ok, warnings} -> {:ok, Enum.reverse(warnings)}
      {:error, _} = error -> error
    end
  end

  defp walk(%Tagged{tag: tag, value: value}, mode, warnings) do
    with {:ok, warnings} <- check_tag(tag, value, mode, warnings) do
      walk(value, mode, warnings)
    end
  end

  defp walk(%Array{inline: inline}, mode, warnings) do
    walk(inline, mode, [ndarray_cycle() | warnings])
  end

  defp walk(%_{}, _mode, warnings), do: {:ok, warnings}

  defp walk(map, mode, warnings) when is_map(map) do
    reduce_walk(Map.values(map), mode, warnings)
  end

  defp walk(list, mode, warnings) when is_list(list), do: reduce_walk(list, mode, warnings)
  defp walk(_other, _mode, warnings), do: {:ok, warnings}

  defp reduce_walk(items, mode, warnings) do
    Enum.reduce_while(items, {:ok, warnings}, fn item, {:ok, warnings} ->
      case walk(item, mode, warnings) do
        {:ok, warnings} -> {:cont, {:ok, warnings}}
        {:error, _} = error -> {:halt, error}
      end
    end)
  end

  defp check_tag(tag, value, mode, warnings) do
    id = tag_to_id(tag)

    cond do
      cyclic?(id) ->
        {:ok, [ndarray_cycle() | warnings]}

      Map.has_key?(catalog().schemas, id) ->
        validate_instance(id, unwrap(value), warnings)

      mode == :permissive ->
        {:ok, [unknown_tag(tag) | warnings]}

      true ->
        Error.wrap(reason: :unresolved_tag, message: "tag #{tag} has no vendored schema")
    end
  end

  defp validate_instance(id, value, warnings) do
    prepared = Map.fetch!(catalog().resolved, id)

    case ExJsonSchema.Validator.validate(prepared, value) do
      :ok -> {:ok, warnings}
      {:error, errors} -> schema_mismatch(id, errors)
    end
  end

  defp cyclic?(id) do
    String.ends_with?(id, [
      "/ndarray-1.0.0",
      "/ndarray-1.1.0",
      "/integer-1.0.0",
      "/integer-1.1.0",
      "/datatype-1.0.0"
    ])
  end

  defp unwrap(%Tagged{value: value}), do: unwrap(value)
  defp unwrap(%Array{}), do: %{}
  defp unwrap(other), do: other

  defp tag_to_id("tag:stsci.edu:asdf/" <> rest), do: "http://stsci.edu/schemas/asdf/" <> rest
  defp tag_to_id(tag), do: tag

  defp ndarray_cycle do
    %Warning{
      reason: :cyclic_ref,
      message: "ndarray and integer schemas reference themselves and are not expanded"
    }
  end

  defp unknown_tag(tag) do
    %Warning{reason: :unresolved_tag, message: "tag #{tag} has no vendored schema"}
  end

  defp schema_mismatch(id, errors) do
    detail = errors |> Enum.map(&schema_error_text/1) |> Enum.join("; ")
    Error.wrap(reason: :schema_mismatch, message: "schema #{id} rejected the value: #{detail}")
  end

  defp schema_error_text(%{error: error}) when is_binary(error), do: error
  defp schema_error_text(%{error: error}), do: inspect(error)
  defp schema_error_text({message, _path}) when is_binary(message), do: message
  defp schema_error_text(other), do: inspect(other)

  defp catalog do
    case :persistent_term.get(@key, :missing) do
      :missing ->
        loaded = load_catalog()
        :persistent_term.put(@key, loaded)
        loaded

      loaded ->
        loaded
    end
  end

  defp load_catalog do
    schemas =
      schema_paths()
      |> Enum.map(&load_file/1)
      |> Map.new()

    ids = schemas |> Map.keys() |> MapSet.new()

    {rewritten, excluded} =
      Enum.reduce(schemas, {%{}, []}, fn {id, schema}, {acc, excluded} ->
        {:ok, schema, more} = Refs.rewrite(schema, id, ids)
        {Map.put(acc, id, schema), more ++ excluded}
      end)

    %{
      ids: ids,
      schemas: rewritten,
      exclusions: Enum.uniq(excluded),
      resolved: resolve_all(rewritten)
    }
  end

  defp resolve_all(schemas) do
    previous = Application.get_env(:ex_json_schema, :remote_schema_resolver)

    Application.put_env(:ex_json_schema, :remote_schema_resolver, fn url ->
      Map.fetch!(schemas, url)
    end)

    try do
      Map.new(schemas, fn {id, schema} ->
        {id, ExJsonSchema.Schema.resolve(schema)}
      end)
    after
      restore_resolver(previous)
    end
  end

  defp restore_resolver(nil), do: Application.delete_env(:ex_json_schema, :remote_schema_resolver)

  defp restore_resolver(previous) do
    Application.put_env(:ex_json_schema, :remote_schema_resolver, previous)
  end

  defp load_file(path) do
    yaml = File.read!(path)
    {:ok, schema, _warnings} = YAML.parse(yaml, limits: schema_limits(), mode: :strict)
    id = Map.fetch!(schema, "id")
    {id, prepare(schema)}
  end

  defp prepare(schema) do
    schema
    |> strip()
    |> Map.put("$schema", @draft4)
  end

  defp strip(map) when is_map(map) do
    map
    |> Map.drop(@annotations)
    |> Map.new(fn {key, value} -> {key, strip(value)} end)
  end

  defp strip(list) when is_list(list), do: Enum.map(list, &strip/1)
  defp strip(other), do: other

  defp schema_paths do
    priv()
    |> Path.join("schemas/stsci.edu/asdf/core/*.yaml")
    |> Path.wildcard()
    |> Enum.sort()
  end

  defp priv, do: :code.priv_dir(:asdf) |> to_string()

  defp schema_limits do
    %ASDF.Limits{ASDF.Limits.default() | max_scalar_bytes: 2_097_152}
  end
end
