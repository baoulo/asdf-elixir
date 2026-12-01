defmodule ASDF.Sink do
  @moduledoc """
  Where `ASDF.write/3` puts bytes.

  A path is a file. `:binary` means the caller wants the bytes back from
  `ASDF.write/3` as `{:ok, binary}`.
  """

  alias ASDF.Error

  @doc """
  Writes `iodata` to `sink`.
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
