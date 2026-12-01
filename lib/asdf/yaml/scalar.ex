defmodule ASDF.YAML.Scalar do
  @moduledoc """
  YAML 1.1 plain-scalar resolution for the types ASDF allows.

  Quoted scalars never reach `resolve_plain/1`. Timestamps stay strings:
  the resolver only accepts null, bool, int, float, and everything else
  is text. `.inf` and `.nan` become IEEE binary64 values.
  """

  @bools %{
    "true" => true,
    "True" => true,
    "TRUE" => true,
    "false" => false,
    "False" => false,
    "FALSE" => false,
    "yes" => true,
    "Yes" => true,
    "YES" => true,
    "no" => false,
    "No" => false,
    "NO" => false,
    "on" => true,
    "On" => true,
    "ON" => true,
    "off" => false,
    "Off" => false,
    "OFF" => false
  }

  @nulls ["~", "null", "Null", "NULL"]

  @hex ~r/\A([-+]?)0x([0-9A-Fa-f]+)\z/
  @octal ~r/\A([-+]?)0([0-7]+)\z/
  @decimal ~r/\A[-+]?(?:0|[1-9][0-9]*)\z/
  @float ~r/\A[-+]?(?:\.[0-9]+|[0-9]+\.[0-9]*)(?:[eE][-+]?[0-9]+)?\z/
  @float_exp ~r/\A[-+]?[0-9]+[eE][-+]?[0-9]+\z/

  @doc """
  Resolves one plain (unquoted, untagged) scalar.
  """
  @spec resolve_plain(String.t()) :: term()
  def resolve_plain(text) when text in @nulls, do: nil

  def resolve_plain(text) when is_map_key(@bools, text), do: Map.fetch!(@bools, text)

  def resolve_plain(text) do
    cond do
      inf?(text) -> infinity(text)
      nan?(text) -> nan()
      Regex.match?(@hex, text) -> hex_int(text)
      Regex.match?(@octal, text) -> octal_int(text)
      Regex.match?(@decimal, text) -> String.to_integer(text)
      Regex.match?(@float, text) or Regex.match?(@float_exp, text) -> parse_float(text)
      true -> text
    end
  end

  @doc """
  Parses text that an explicit `!!int` tag claims is an integer.
  """
  @spec parse_int(String.t()) :: {:ok, integer()} | :error
  def parse_int(text) do
    cond do
      Regex.match?(@hex, text) -> {:ok, hex_int(text)}
      Regex.match?(@octal, text) -> {:ok, octal_int(text)}
      Regex.match?(@decimal, text) -> {:ok, String.to_integer(text)}
      true -> :error
    end
  end

  @doc """
  Parses text that an explicit `!!bool` tag claims is a boolean.

  Accepts the YAML 1.1 spellings (`yes`/`no`, `on`/`off`, `true`/`false`).
  """
  @spec parse_bool(String.t()) :: {:ok, boolean()} | :error
  def parse_bool(text) when is_map_key(@bools, text), do: {:ok, Map.fetch!(@bools, text)}
  def parse_bool(_text), do: :error

  @doc """
  Parses text that an explicit `!!float` tag claims is a float.
  """
  @spec parse_float_text(String.t()) :: {:ok, float()} | :error
  def parse_float_text(text) do
    cond do
      inf?(text) -> {:ok, infinity(text)}
      nan?(text) -> {:ok, nan()}
      Regex.match?(@float, text) or Regex.match?(@float_exp, text) -> {:ok, parse_float(text)}
      Regex.match?(@decimal, text) -> {:ok, String.to_integer(text) * 1.0}
      true -> :error
    end
  end

  defp inf?(text),
    do: text in [".inf", "+.inf", "-.inf", ".Inf", ".INF", "+.Inf", "-.Inf", "+.INF", "-.INF"]

  defp nan?(text), do: text in [".nan", ".NaN", ".NAN"]

  defp infinity("-" <> _), do: pack_inf(1)
  defp infinity(_text), do: pack_inf(0)

  defp pack_inf(sign) do
    <<value::float-64>> = <<sign::1, 2047::11, 0::52>>
    value
  end

  defp nan do
    <<value::float-64>> = <<0::1, 2047::11, 1::52>>
    value
  end

  defp hex_int(text) do
    [_, sign, digits] = Regex.run(@hex, text)
    apply_sign(sign, String.to_integer(digits, 16))
  end

  defp octal_int(text) do
    [_, sign, digits] = Regex.run(@octal, text)
    apply_sign(sign, String.to_integer(digits, 8))
  end

  defp apply_sign("-", value), do: -value
  defp apply_sign(_, value), do: value

  defp parse_float(text) do
    normalized = if String.contains?(text, "."), do: text, else: insert_decimal(text)
    String.to_float(normalized)
  end

  defp insert_decimal(text) do
    [coeff, exp] = Regex.run(~r/\A([-+]?[0-9]+)([eE].+)\z/, text, capture: :all_but_first)
    coeff <> ".0" <> exp
  end
end
