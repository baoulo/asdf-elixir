defmodule ASDF do
  @moduledoc """
  Reader and writer for the Advanced Scientific Data Format.

  This library implements the scientific ASDF format used for hierarchical
  metadata and binary arrays. It is not the asdf version manager.

  The file-format header is recognized by `ASDF.Header`. Opening a dataset,
  reading the YAML tree, and writing files land in later stages. Until those
  functions exist, this module only reports the library version.
  """

  @doc """
  Library version from the application specification.
  """
  @spec version() :: String.t()
  def version do
    :asdf
    |> Application.spec(:vsn)
    |> List.to_string()
  end
end
