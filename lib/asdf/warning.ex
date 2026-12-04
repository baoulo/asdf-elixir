defmodule ASDF.Warning do
  @moduledoc """
  A recovery this library records in `:permissive` mode.

  The same input in `:strict` mode returns `{:error, %ASDF.Error{}}` and
  produces no warning. `reason` matches the error reason the strict path
  would have used, such as `:duplicate_key`.

  ## Examples

      iex> yaml = "%YAML 1.1\\n---\\na: 1\\na: 2\\n...\\n"
      ...> {:ok, %{"a" => 2}, [warning]} = ASDF.YAML.parse(yaml, mode: :permissive)
      ...> {warning.reason, warning.message}
      {:duplicate_key, "duplicate mapping key \\"a\\"; kept the last value"}
  """

  @enforce_keys [:reason, :message]
  defstruct [:reason, :message, :line, :offset]

  @typedoc """
  One recovery.

    * `:reason` — stable atom, the same atom strict mode would return
    * `:message` — short description of what was kept
    * `:line` — one-based line, or `nil` when the parser has no line
    * `:offset` — zero-based byte index, or `nil`
  """
  @type t :: %__MODULE__{
          reason: atom(),
          message: String.t(),
          line: pos_integer() | nil,
          offset: non_neg_integer() | nil
        }
end
