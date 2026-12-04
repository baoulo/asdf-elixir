defmodule ASDF.Sink do
  @moduledoc """
  Where `ASDF.write/3` puts bytes.

  A path is a file. `:binary` means the caller wants the bytes back from
  `ASDF.write/3` as `{:ok, binary}`.
  """

  alias ASDF.Error

  @doc """
  Writes `iodata` to `sink`.

  `sink` is `:binary` or a filesystem path. `iodata` is a binary or an
  iodata list. `:binary` returns `{:ok, bytes}`. A path returns `:ok`, or
  `{:error, %ASDF.Error{reason: :io}}` when the write fails. Does not raise.

  ## Examples

      iex> ASDF.Sink.put(:binary, ["ab", "c"])
      {:ok, "abc"}

      iex> path = Path.join([System.tmp_dir!(), "asdf-missing-sink", "nope.asdf"])
      ...> {:error, error} = ASDF.Sink.put(path, "hi")
      ...> error.reason
      :io
  """
  @spec put(Path.t() | :binary, iodata()) :: :ok | {:ok, binary()} | {:error, Error.t()}
  def put(:binary, iodata), do: {:ok, IO.iodata_to_binary(iodata)}

  def put(path, iodata) when is_binary(path) do
    case File.write(path, iodata) do
      :ok ->
        :ok

      {:error, reason} ->
        Error.wrap(reason: :io, source: path, message: "failed to write #{path}: #{reason}")
    end
  end
end
