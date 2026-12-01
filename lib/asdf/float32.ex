defmodule ASDF.Float32 do
  @moduledoc """
  An IEEE binary32 value kept as 32 bits.

  Elixir's float is binary64. `to_float/1` widens, and that widening is not
  the default view of an array.
  """

  @enforce_keys [:bits]
  defstruct [:bits]

  @type t :: %__MODULE__{bits: non_neg_integer()}

  @doc """
  Widens these bits to an Elixir float.
  """
  @spec to_float(t()) :: float()
  def to_float(%__MODULE__{bits: bits}) do
    <<value::float-32-big>> = <<bits::unsigned-big-32>>
    value
  end
end
