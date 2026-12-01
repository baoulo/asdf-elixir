defmodule ASDF.Tagged do
  @moduledoc """
  A YAML node whose tag this library did not turn into another struct.

  `tag` is the expanded tag URI as a binary. `value` is the node's ordinary
  content: a map, a list, or a scalar. Nothing in this struct names a module.
  """

  @enforce_keys [:tag, :value]
  defstruct [:tag, :value]

  @type t :: %__MODULE__{tag: String.t(), value: term()}
end
