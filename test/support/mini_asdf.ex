defmodule ASDF.Test.MiniASDF do
  @moduledoc false

  @doc """
  A file-format header plus one YAML 1.1 tree. `body` is the mapping under
  the core `asdf-1.1.0` tag.
  """
  def document(body \\ "hello: world\n") when is_binary(body) do
    body = if String.ends_with?(body, "\n"), do: body, else: body <> "\n"

    "#ASDF 1.0.0\n#ASDF_STANDARD 1.5.0\n%YAML 1.1\n%TAG ! tag:stsci.edu:asdf/\n--- !core/asdf-1.1.0\n" <>
      body <> "...\n"
  end

  def yaml(body) when is_binary(body) do
    body = if String.ends_with?(body, "\n"), do: body, else: body <> "\n"
    "%YAML 1.1\n---\n" <> body <> "...\n"
  end

  def open(body, opts \\ []) do
    ASDF.open({:binary, document(body)}, opts)
  end
end
