defmodule ASDF.Registry do
  @moduledoc """
  Opt-in handlers for YAML tags.

  Nothing is registered by default. A tag with no handler stays an
  `%ASDF.Tagged{}`. The tag string is never turned into a module name.

  A handler is a module with `decode/1` returning `{:ok, term}` or
  `{:error, %ASDF.Error{}}`. Registering one is the caller's decision.
  """

  @key {__MODULE__, :handlers}

  @doc """
  Registers `module` as the handler for `tag`.
  """
  @spec register(String.t(), module()) :: :ok
  def register(tag, module) when is_binary(tag) and is_atom(module) do
    :persistent_term.put(@key, Map.put(handlers(), tag, module))
    :ok
  end

  @doc """
  Removes one handler, or every handler when the tag is omitted.
  """
  @spec unregister(String.t() | :all) :: :ok
  def unregister(tag \\ :all)

  def unregister(:all) do
    :persistent_term.put(@key, %{})
    :ok
  end

  def unregister(tag) when is_binary(tag) do
    :persistent_term.put(@key, Map.delete(handlers(), tag))
    :ok
  end

  @doc """
  Returns the registered module, or `:error` when the tag is left as data.
  """
  @spec fetch(String.t()) :: {:ok, module()} | :error
  def fetch(tag) when is_binary(tag), do: Map.fetch(handlers(), tag)

  defp handlers do
    :persistent_term.get(@key, %{})
  end
end
