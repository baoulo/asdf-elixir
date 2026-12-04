defmodule ASDF.Float16 do
  @moduledoc """
  An IEEE binary16 value kept as 16 bits.

  `bits` is an integer from `0` to `0xFFFF`. The sign is the high bit, the
  exponent is the next 5 bits, and the fraction is the low 10 bits.
  `0x3C00` is `1.0`. `0x0000` is `0.0` and `0x8000` is `-0.0`.

  `to_float/1` widens finite values, including subnormals, to binary64.
  Infinity (`0x7C00`, `0xFC00`) and NaN raise `ASDF.Error` with
  `reason: :unsupported_float`. This runtime rejects non-finite floats.
  The default array view does not call `to_float/1`.
  """

  alias ASDF.Error

  @enforce_keys [:bits]
  defstruct [:bits]

  @typedoc """
  One binary16 value.

    * `:bits` — the 16-bit pattern, `0..0xFFFF`
  """
  @type t :: %__MODULE__{bits: non_neg_integer()}

  @doc """
  Widens `float16` to an Elixir float.

  `float16` is an `%ASDF.Float16{}`. Finite values, including subnormals
  and signed zero, return a float. Infinity and NaN raise `ASDF.Error`
  with `reason: :unsupported_float`.

  ## Examples

      iex> ASDF.Float16.to_float(%ASDF.Float16{bits: 0x3C00})
      1.0

      iex> ASDF.Float16.to_float(%ASDF.Float16{bits: 0xBC00})
      -1.0

      iex> ASDF.Float16.to_float(%ASDF.Float16{bits: 0x8000})
      -0.0

      iex> ASDF.Float16.to_float(%ASDF.Float16{bits: 0x7C00})
      ** (ASDF.Error) float16 infinity is not representable on this runtime

      iex> ASDF.Float16.to_float(%ASDF.Float16{bits: 0x7E00})
      ** (ASDF.Error) float16 NaN is not representable on this runtime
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

  defp inf(_sign) do
    raise Error,
      reason: :unsupported_float,
      message: "float16 infinity is not representable on this runtime"
  end

  defp nan do
    raise Error,
      reason: :unsupported_float,
      message: "float16 NaN is not representable on this runtime"
  end
end
