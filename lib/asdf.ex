defmodule ASDF do
  @moduledoc """
  Reader for the Advanced Scientific Data Format.

  This is the scientific ASDF format (`#ASDF` files). It is not the asdf
  version manager.

  `open/2` reads the header and the YAML tree. It does not read block
  payloads. `blocks/1` stays empty until the block scanner is in place;
  `info/1` reports `blocks_scanned: false` so an empty block list is not
  mistaken for a file with no blocks.

  Unknown YAML tags are `%ASDF.Tagged{}` values. Their tag field is a
  string. The parser does not create atoms from file contents.
  """

  alias ASDF.Error
  alias ASDF.Handle
  alias ASDF.Info

  @doc """
  Library version from the application specification.
  """
  @spec version() :: String.t()
  def version do
    :asdf |> Application.spec(:vsn) |> List.to_string()
  end

  @doc """
  Opens a filesystem path or `{:binary, bytes}`.

  Options:

    * `:mode` — `:strict` (default) or `:permissive`
    * `:limits` — an `ASDF.Limits` struct or a keyword list of its fields
    * `:allow_external` — stored on the handle; external paths are not opened
    * `:validate` — stored on the handle; schema validation is not run yet
  """
  @spec open(Path.t() | {:binary, binary()}, keyword()) :: {:ok, Handle.t()} | {:error, Error.t()}
  def open(source, opts \\ []) when is_list(opts), do: ASDF.Reader.open(source, opts)

  @doc """
  Like `open/2`, but raises `ASDF.Error`.
  """
  @spec open!(Path.t() | {:binary, binary()}, keyword()) :: Handle.t()
  def open!(source, opts \\ []) do
    unwrap!(open(source, opts))
  end

  @doc """
  Closes the file descriptor held by `handle`. A second close is `:ok`.
  """
  @spec close(Handle.t()) :: :ok
  def close(%Handle{} = handle), do: ASDF.Reader.close(handle)

  @doc """
  Like `close/1`, but raises `ASDF.Error`.
  """
  @spec close!(Handle.t()) :: :ok
  def close!(handle), do: unwrap!(close(handle))

  @doc """
  Header version, standard-version comment, and tree size.

  Block payloads are not read. `block_count` is nil because blocks are not
  scanned yet.
  """
  @spec info(Handle.t()) :: {:ok, Info.t()} | {:error, Error.t()}
  def info(%Handle{} = handle), do: ASDF.Reader.info(handle)

  @doc """
  Like `info/1`, but raises `ASDF.Error`.
  """
  @spec info!(Handle.t()) :: Info.t()
  def info!(handle), do: unwrap!(info(handle))

  @doc """
  The YAML tree. Array blocks, if the file has any, are not decoded.
  """
  @spec tree(Handle.t()) :: {:ok, term()} | {:error, Error.t()}
  def tree(%Handle{} = handle), do: ASDF.Reader.tree(handle)

  @doc """
  Like `tree/1`, but raises `ASDF.Error`.
  """
  @spec tree!(Handle.t()) :: term()
  def tree!(handle), do: unwrap!(tree(handle))

  @doc """
  The tree again.

  When ndarray nodes exist they stay lazy. Until the block scanner runs,
  this is the same value as `tree/1`.
  """
  @spec metadata(Handle.t()) :: {:ok, term()} | {:error, Error.t()}
  def metadata(%Handle{} = handle), do: tree(handle)

  @doc """
  Like `metadata/1`, but raises `ASDF.Error`.
  """
  @spec metadata!(Handle.t()) :: term()
  def metadata!(handle), do: unwrap!(metadata(handle))

  @doc """
  Block headers.

  Not scanned yet. Returns `{:ok, []}` while `info/1` reports
  `blocks_scanned: false`.
  """
  @spec blocks(Handle.t()) :: {:ok, []} | {:error, Error.t()}
  def blocks(%Handle{} = handle), do: ASDF.Reader.blocks(handle)

  @doc """
  Like `blocks/1`, but raises `ASDF.Error`.
  """
  @spec blocks!(Handle.t()) :: []
  def blocks!(handle), do: unwrap!(blocks(handle))

  defp unwrap!({:ok, value}), do: value
  defp unwrap!(:ok), do: :ok
  defp unwrap!({:error, %Error{} = error}), do: raise(error)
end
