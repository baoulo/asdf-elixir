defmodule ASDF.Complex do
  @moduledoc """
  A complex number from `complex64` or `complex128`.

  `real` and `imag` follow the array's float width. `complex128` stores
  Elixir floats. `complex64` stores `%ASDF.Float32{}` unless `ASDF.Array.to_list/2`
  is called with `widen: true`, which stores Elixir floats in both fields.
  `float16` is not a complex component.

  ## Examples

      iex> z = %ASDF.Complex{real: 1.0, imag: -2.0}
      ...> {z.real, z.imag}
      {1.0, -2.0}
  """

  @enforce_keys [:real, :imag]
  defstruct [:real, :imag]

  @typedoc """
  One complex value.

    * `:real` — real part, an Elixir number or an `%ASDF.Float32{}`
    * `:imag` — imaginary part, same type as `:real`
  """
  @type t :: %__MODULE__{real: number() | ASDF.Float32.t(), imag: number() | ASDF.Float32.t()}
end
