defmodule ASDF.Handle do
  @moduledoc """
  An open ASDF source.

  The struct is a reference to the process that holds the file descriptor
  and the parsed tree. `ASDF.close/1` closes the descriptor and stops that
  process. Further calls return `{:error, %ASDF.Error{reason: :closed}}`.
  """

  @enforce_keys [:pid]
  defstruct [:pid]

  @type t :: %__MODULE__{pid: pid()}
end
