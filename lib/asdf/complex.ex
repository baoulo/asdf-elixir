defmodule ASDF.Complex do
  @moduledoc """
  A complex number from `complex64` or `complex128`.

  `real` and `imag` follow the same rules as the matching float width:
  binary64 becomes an Elixir float, binary32 stays an `ASDF.Float32`.
  """

  @enforce_keys [:real, :imag]
  defstruct [:real, :imag]

  @type t :: %__MODULE__{real: number() | ASDF.Float32.t(), imag: number() | ASDF.Float32.t()}
end
