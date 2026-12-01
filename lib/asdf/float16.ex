defmodule ASDF.Float16 do
  @moduledoc """
  An IEEE binary16 value kept as 16 bits.

  `to_float/1` widens to binary64. Subnormals, infinities, and NaN are handled.
  The default array view does not call it.
  """

  @enforce_keys [:bits]
  defstruct [:bits]

  @type t :: %__MODULE__{bits: non_neg_integer()}

  @doc """
  Widens these bits to an Elixir float.
  """
  @spec to_float(t()) :: float()
  def to_float(%__MODULE__{bits: bits}) when bits in 0..0xFFFF do
    sign = Bitwise.bsr(bits, 15)
    exp = Bitwise.band(Bitwise.bsr(bits, 10), 0x1F)
    frac = Bitwise.band(bits, 0x3FF)

    cond do
      exp == 0 and frac == 0 ->
        signed_zero(sign)

      exp == 0 ->
        # subnormal: value = (-1)^sign * 2^-14 * (frac / 1024)
        frac / 1024 * :math.pow(2, -14) * sign_of(sign)

      exp == 31 and frac == 0 ->
        inf(sign)

      exp == 31 ->
        nan()

      true ->
        <<value::float-64-big>> = <<sign::1, exp - 15 + 1023::unsigned-11, frac::10, 0::42>>
        value
    end
  end

  defp signed_zero(1) do
    <<value::float-64-big>> = <<1::1, 0::63>>
    value
  end

  defp signed_zero(_sign) do
    0.0
  end

  defp sign_of(1), do: -1.0
  defp sign_of(_), do: 1.0

  defp inf(sign) do
    <<value::float-64-big>> = <<sign::1, 2047::11, 0::52>>
    value
  end

  defp nan do
    <<value::float-64-big>> = <<0::1, 2047::11, 1::52>>
    value
  end
end
