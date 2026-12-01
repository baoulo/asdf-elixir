defmodule ASDF.Source do
  @moduledoc """
  A readable byte range: a local file or an in-memory binary.

  `pread/3` never reads more than the caller asks for. Callers compute the
  length before they call it. `close/1` releases a file descriptor and is
  safe to call twice.
  """

  alias ASDF.Error

  defstruct [:kind, :path, :io, :data, :size]

  @type t :: %__MODULE__{
          kind: :file | :binary,
          path: String.t() | nil,
          io: :file.io_device() | nil,
          data: binary() | nil,
          size: non_neg_integer()
        }

  @doc """
  Opens `source`. A path is a filesystem path. `{:binary, bytes}` is memory.
  """
  @spec open(Path.t() | {:binary, binary()}) :: {:ok, t()} | {:error, Error.t()}
  def open({:binary, data}) when is_binary(data) do
    {:ok, %__MODULE__{kind: :binary, data: data, size: byte_size(data)}}
  end

  def open(path) when is_binary(path) do
    case :file.open(path, [:read, :binary, :raw]) do
      {:ok, io} ->
        case :file.position(io, {:eof, 0}) do
          {:ok, size} when is_integer(size) and size >= 0 ->
            {:ok, 0} = :file.position(io, :bof)
            {:ok, %__MODULE__{kind: :file, path: path, io: io, size: size}}

          {:error, reason} ->
            :file.close(io)
            io_error(path, reason)
        end

      {:error, reason} ->
        io_error(path, reason)
    end
  end

  def open(other) do
    Error.wrap(
      reason: :bad_source,
      message: "ASDF source must be a path or {:binary, bytes}, got #{inspect(other)}"
    )
  end

  @doc """
  Reads `length` bytes at `offset`. A short read means the source ended.
  """
  @spec pread(t(), non_neg_integer(), non_neg_integer()) ::
          {:ok, binary()} | {:error, Error.t()}
  def pread(%__MODULE__{kind: :binary, data: data, size: size}, offset, length)
      when is_integer(offset) and offset >= 0 and is_integer(length) and length >= 0 do
    cond do
      offset > size ->
        Error.wrap(
          reason: :offset_out_of_range,
          offset: offset,
          source: :binary,
          message: "read starts past the end of the binary"
        )

      offset == size or length == 0 ->
        {:ok, <<>>}

      true ->
        take = min(length, size - offset)
        {:ok, binary_part(data, offset, take)}
    end
  end

  def pread(%__MODULE__{kind: :file, io: io, path: path, size: size}, offset, length)
      when is_integer(offset) and offset >= 0 and is_integer(length) and length >= 0 do
    cond do
      offset > size -> past_end(path, offset)
      length == 0 -> {:ok, <<>>}
      true -> file_pread(io, path, offset, length)
    end
  end

  defp past_end(path, offset) do
    Error.wrap(
      reason: :offset_out_of_range,
      offset: offset,
      source: path,
      message: "read starts past the end of #{path}"
    )
  end

  defp file_pread(io, path, offset, length) do
    case :file.pread(io, offset, length) do
      {:ok, bin} when is_binary(bin) -> {:ok, bin}
      :eof -> {:ok, <<>>}
      {:error, reason} -> io_error(path, reason, offset)
    end
  end

  @doc """
  Opens a second descriptor on the same bytes.

  Streams use this so stopping the stream does not close the caller's source.
  """
  @spec reopen(t()) :: {:ok, t()} | {:error, Error.t()}
  def reopen(%__MODULE__{kind: :binary, data: data}), do: open({:binary, data})
  def reopen(%__MODULE__{kind: :file, path: path}), do: open(path)

  @doc """
  Closes a file source. A binary source has nothing to close.
  """
  @spec close(t()) :: :ok
  def close(%__MODULE__{kind: :file, io: io}) when io != nil, do: :file.close(io)
  def close(%__MODULE__{}), do: :ok

  @spec label(t()) :: String.t() | :binary
  def label(%__MODULE__{kind: :binary}), do: :binary
  def label(%__MODULE__{path: path}), do: path

  defp io_error(path, reason, offset \\ nil) do
    Error.wrap(
      reason: :io,
      source: path,
      offset: offset,
      message: "failed to read #{path}: #{:file.format_error(reason)}"
    )
  end
end
