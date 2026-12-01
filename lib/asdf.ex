defmodule ASDF do
  @moduledoc """
  Reader for the Advanced Scientific Data Format.

  This is the scientific ASDF format (`#ASDF` files). It is not the asdf
  version manager.

  `open/2` reads the header, the YAML tree, and block headers. It does not
  read block payloads. `info/1` reports `blocks_scanned: true` and
  `block_count` after that scan. ndarray nodes in the tree are
  `%ASDF.Array{}` views. `read/2` returns one of those views; `stream/2`
  yields axis-0 chunks.

  Unknown YAML tags are `%ASDF.Tagged{}` values. Their tag field is a
  string. The parser does not create atoms from file contents.
  """

  alias ASDF.Block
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
    * `:validate` — when true, `open/2` checks known tags against the vendored core schemas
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
  Header version, standard-version comment, tree size, and block count.

  Block payloads are not read.
  """
  @spec info(Handle.t()) :: {:ok, Info.t()} | {:error, Error.t()}
  def info(%Handle{} = handle), do: ASDF.Reader.info(handle)

  @doc """
  Like `info/1`, but raises `ASDF.Error`.
  """
  @spec info!(Handle.t()) :: Info.t()
  def info!(handle), do: unwrap!(info(handle))

  @doc """
  The YAML tree. ndarray nodes are lazy `%ASDF.Array{}` values. Their
  payloads are not decoded.
  """
  @spec tree(Handle.t()) :: {:ok, term()} | {:error, Error.t()}
  def tree(%Handle{} = handle), do: ASDF.Reader.tree(handle)

  @doc """
  Like `tree/1`, but raises `ASDF.Error`.
  """
  @spec tree!(Handle.t()) :: term()
  def tree!(handle), do: unwrap!(tree(handle))

  @doc """
  The tree again. ndarray nodes stay lazy, same as `tree/1`.
  """
  @spec metadata(Handle.t()) :: {:ok, term()} | {:error, Error.t()}
  def metadata(%Handle{} = handle), do: tree(handle)

  @doc """
  Like `metadata/1`, but raises `ASDF.Error`.
  """
  @spec metadata!(Handle.t()) :: term()
  def metadata!(handle), do: unwrap!(metadata(handle))

  @doc """
  Block headers. Payloads are not included.
  """
  @spec blocks(Handle.t()) :: {:ok, [Block.t()]} | {:error, Error.t()}
  def blocks(%Handle{} = handle), do: ASDF.Reader.blocks(handle)

  @doc """
  Like `blocks/1`, but raises `ASDF.Error`.
  """
  @spec blocks!(Handle.t()) :: [Block.t()]
  def blocks!(handle), do: unwrap!(blocks(handle))

  @doc """
  Walks `path` from the tree root.

  String steps are mapping keys. Non-negative integers index a YAML
  sequence. `%ASDF.Tagged{}` nodes are stepped through. An ndarray is
  returned as an `%ASDF.Array{}` and is not decoded.
  """
  @spec read(Handle.t(), [String.t() | non_neg_integer()]) :: {:ok, term()} | {:error, Error.t()}
  def read(%Handle{} = handle, path) when is_list(path), do: ASDF.Reader.read(handle, path)

  @doc """
  Like `read/2`, but raises `ASDF.Error`.
  """
  @spec read!(Handle.t(), [String.t() | non_neg_integer()]) :: term()
  def read!(handle, path), do: unwrap!(read(handle, path))

  @doc """
  A stream of axis-0 chunks for the ndarray at `path`.

  Stopping the stream closes the descriptor it opened. The handle stays open.
  """
  @spec stream(Handle.t(), [String.t() | non_neg_integer()]) ::
          {:ok, Enumerable.t()} | {:error, Error.t()}
  def stream(%Handle{} = handle, path) when is_list(path), do: ASDF.Reader.stream(handle, path)

  @doc """
  Like `stream/2`, but raises `ASDF.Error`.
  """
  @spec stream!(Handle.t(), [String.t() | non_neg_integer()]) :: Enumerable.t()
  def stream!(handle, path), do: unwrap!(stream(handle, path))

  @doc """
  Checks known tags in the tree against the vendored core schemas.

  Unknown tags are `reason: :unresolved_tag` in `:strict` mode. The values
  stay `%ASDF.Tagged{}` either way. This does not fetch schemas.
  """
  @spec validate(Handle.t()) :: {:ok, [ASDF.Warning.t()]} | {:error, Error.t()}
  def validate(%Handle{} = handle), do: ASDF.Reader.validate(handle)

  @doc """
  Like `validate/1`, but raises `ASDF.Error`.
  """
  @spec validate!(Handle.t()) :: [ASDF.Warning.t()]
  def validate!(handle), do: unwrap!(validate(handle))

  @doc """
  Writes one ASDF 1.0.0 file.

  `sink` is a path, or `:binary` when the caller wants `{:ok, bytes}`.
  See `ASDF.Writer` for tags, blocks, and external paths.
  """
  @spec write(Path.t() | :binary, term(), keyword()) ::
          :ok | {:ok, binary()} | {:error, Error.t()}
  def write(sink, tree, opts \\ []) when is_list(opts), do: ASDF.Writer.write(sink, tree, opts)

  @doc """
  Like `write/3`, but raises `ASDF.Error`.
  """
  @spec write!(Path.t() | :binary, term(), keyword()) :: :ok | binary()
  def write!(sink, tree, opts \\ []) do
    case write(sink, tree, opts) do
      :ok -> :ok
      {:ok, binary} when is_binary(binary) -> binary
      {:error, %Error{} = error} -> raise error
    end
  end

  defp unwrap!({:ok, value}), do: value
  defp unwrap!(:ok), do: :ok
  defp unwrap!({:error, %Error{} = error}), do: raise(error)
end
