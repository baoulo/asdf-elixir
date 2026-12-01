defmodule ASDF.Warning do
  @moduledoc """
  A recovery this library is willing to admit.

  Permissive mode records one of these instead of failing. Strict mode does
  not produce them for the same input: it returns `ASDF.Error`.
  """

  @enforce_keys [:reason, :message]
  defstruct [:reason, :message, :line, :offset]

  @type t :: %__MODULE__{
          reason: atom(),
          message: String.t(),
          line: pos_integer() | nil,
          offset: non_neg_integer() | nil
        }
end
