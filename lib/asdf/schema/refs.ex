defmodule ASDF.Schema.Refs do
  @moduledoc """
  Resolves `$ref` inside the vendored schema set.

  A seen-set stops a cycle. An `http` or `https` target that is not one of
  the vendored ids is `reason: :remote_ref` and is not fetched. References
  into unit, time, FITS, or WCS schemas are recorded as exclusions and
  replaced with a schema that accepts nothing, so those branches are not
  reported as valid.
  """

  alias ASDF.Error

  @excluded ["/unit/", "/fits/", "/wcs/", "/time/"]

  @doc """
  Rewrites `$ref` values in `schema` against `ids`.

  `schema` is a JSON Schema term. `base_id` is the URI of the document that
  contains it. `ids` is a `MapSet` of vendored URIs. Relative refs are joined
  onto `base_id`. A ref in `ids` is rewritten to that absolute URI. A fragment
  (`#...`) is left in place. A ref whose URL contains `/unit/`, `/fits/`,
  `/wcs/`, or `/time/` is removed and the node becomes `%{"not" => %{}}`.
  Any other URL is `{:error, %ASDF.Error{reason: :remote_ref}}`.

  Returns `{:ok, schema, excluded}` where `excluded` lists the replaced URLs.
  Does not raise and does not fetch.

  ## Examples

      iex> ids = MapSet.new(["http://example.test/a"])
      ...> {:ok, schema, []} =
      ...>   ASDF.Schema.Refs.rewrite(%{"$ref" => "http://example.test/a"}, "http://example.test/a", ids)
      ...> schema
      %{"$ref" => "http://example.test/a"}

      iex> missing = %{"$ref" => "http://example.test/missing"}
      ...> {:error, error} = ASDF.Schema.Refs.rewrite(missing, "http://example.test/a", MapSet.new())
      ...> error.reason
      :remote_ref

      iex> unit = %{"$ref" => "http://example.test/unit/a"}
      ...> {:ok, schema, [url]} = ASDF.Schema.Refs.rewrite(unit, "http://example.test/a", MapSet.new())
      ...> {schema, String.contains?(url, "/unit/")}
      {%{"not" => %{}}, true}
  """
  @spec rewrite(term(), String.t(), MapSet.t()) ::
          {:ok, term(), [String.t()]} | {:error, Error.t()}
  def rewrite(schema, base_id, ids) when is_binary(base_id) do
    case walk(schema, base_id, ids, []) do
      {:ok, schema, excluded} -> {:ok, schema, excluded}
      {:error, _} = error -> error
    end
  end

  @doc """
  Follows absolute `$ref` values.

  `schema` is a JSON Schema term. `seen` is a `MapSet` of ids already
  entered. `fetch` is a one-argument function from id to schema, or `nil`
  when the id is outside the set.

  Returns `:ok`. Re-entering an id is `{:error, %ASDF.Error{reason: :cyclic_ref}}`.
  A ref `fetch` does not know is `reason: :remote_ref`. A fragment ref
  (`#...`) stays in the document and is not walked. Does not raise.

  ## Examples

      iex> ASDF.Schema.Refs.detect(%{"type" => "object"}, MapSet.new(), fn _id -> nil end)
      :ok

      iex> seen = MapSet.new(["http://example.test/a"])
      ...> {:error, error} = ASDF.Schema.Refs.detect(%{"$ref" => "http://example.test/a"}, seen, fn _ -> nil end)
      ...> error.reason
      :cyclic_ref

      iex> ref = %{"$ref" => "http://example.test/a"}
      ...> {:error, error} = ASDF.Schema.Refs.detect(ref, MapSet.new(), fn _ -> nil end)
      ...> error.reason
      :remote_ref
  """
  @spec detect(term(), MapSet.t(), (String.t() -> term() | nil)) :: :ok | {:error, Error.t()}
  def detect(schema, seen, fetch) when is_function(fetch, 1) do
    follow(schema, seen, fetch)
  end

  defp walk(%{"$ref" => ref} = node, base_id, ids, excluded) do
    case retarget(node, ref, base_id, ids, excluded) do
      {:ok, node, excluded} -> walk_siblings(node, base_id, ids, excluded)
      {:error, _} = error -> error
    end
  end

  defp walk(map, base_id, ids, excluded) when is_map(map) do
    Enum.reduce_while(map, {:ok, %{}, excluded}, fn {key, value}, {:ok, acc, excluded} ->
      case walk(value, base_id, ids, excluded) do
        {:ok, value, excluded} -> {:cont, {:ok, Map.put(acc, key, value), excluded}}
        {:error, _} = error -> {:halt, error}
      end
    end)
  end

  defp walk(list, base_id, ids, excluded) when is_list(list) do
    Enum.reduce_while(list, {:ok, [], excluded}, fn value, {:ok, acc, excluded} ->
      case walk(value, base_id, ids, excluded) do
        {:ok, value, excluded} -> {:cont, {:ok, [value | acc], excluded}}
        {:error, _} = error -> {:halt, error}
      end
    end)
    |> case do
      {:ok, acc, excluded} -> {:ok, Enum.reverse(acc), excluded}
      error -> error
    end
  end

  defp walk(other, _base_id, _ids, excluded), do: {:ok, other, excluded}

  defp retarget(node, ref, base_id, ids, excluded) do
    case target(ref, base_id, ids) do
      {:ok, absolute} ->
        {:ok, Map.put(node, "$ref", absolute), excluded}

      {:fragment, _ref} ->
        {:ok, node, excluded}

      {:excluded, url} ->
        {:ok, node |> Map.delete("$ref") |> Map.put("not", %{}), [url | excluded]}

      {:remote, url} ->
        remote(url)
    end
  end

  defp walk_siblings(node, base_id, ids, excluded) do
    rest = Map.delete(node, "$ref")

    case walk(rest, base_id, ids, excluded) do
      {:ok, rest, excluded} -> {:ok, Map.merge(rest, Map.take(node, ["$ref"])), excluded}
      {:error, _} = error -> error
    end
  end

  defp target("#" <> _ = ref, _base_id, _ids), do: {:fragment, ref}

  defp target(ref, base_id, ids) do
    url = join(base_id, ref)

    cond do
      MapSet.member?(ids, url) -> {:ok, url}
      Enum.any?(@excluded, &String.contains?(url, &1)) -> {:excluded, url}
      true -> {:remote, url}
    end
  end

  defp join(_base, "http://" <> _ = url), do: url
  defp join(_base, "https://" <> _ = url), do: url

  defp join(base, relative) do
    dir = base |> String.split("/") |> Enum.drop(-1)
    parts = dir ++ String.split(relative, "/")

    parts
    |> Enum.reduce([], fn
      ".", acc -> acc
      "..", [_ | acc] -> acc
      part, acc -> [part | acc]
    end)
    |> Enum.reverse()
    |> Enum.join("/")
  end

  defp follow(%{"$ref" => ref}, seen, fetch) do
    follow_ref(ref, seen, fetch)
  end

  defp follow(map, seen, fetch) when is_map(map) do
    reduce_ok(Map.values(map), seen, fetch)
  end

  defp follow(list, seen, fetch) when is_list(list), do: reduce_ok(list, seen, fetch)
  defp follow(_other, _seen, _fetch), do: :ok

  defp follow_ref("#" <> _, _seen, _fetch), do: :ok

  defp follow_ref(ref, seen, fetch) do
    if MapSet.member?(seen, ref) do
      Error.wrap(reason: :cyclic_ref, message: "schema #{ref} references itself")
    else
      case fetch.(ref) do
        nil -> remote(ref)
        schema -> follow(schema, MapSet.put(seen, ref), fetch)
      end
    end
  end

  defp reduce_ok(items, seen, fetch) do
    Enum.reduce_while(items, :ok, fn item, :ok ->
      case follow(item, seen, fetch) do
        :ok -> {:cont, :ok}
        {:error, _} = error -> {:halt, error}
      end
    end)
  end

  defp remote(url) do
    Error.wrap(
      reason: :remote_ref,
      message: "schema ref #{url} is outside the vendored set and is not fetched"
    )
  end
end
