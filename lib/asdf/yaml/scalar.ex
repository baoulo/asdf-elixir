defmodule ASDF.YAML.Scalar do
  @moduledoc """
  YAML 1.1 plain-scalar resolution for the types ASDF allows.

  Quoted scalars never reach `resolve_plain/1`. Timestamps stay strings:
  the resolver only accepts null, bool, int, float, and everything else
  is text. `.inf` and `.nan` are `{:unsupported_float, _}`: this runtime
  rejects non-finite floats, and the YAML walker turns that into an error.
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
  Resolves one plain scalar.

  `text` is unquoted and untagged. Returns `nil` for `~`, `null`, `Null`,
  and `NULL`. Returns `true` or `false` for the YAML 1.1 spellings `true`,
  `false`, `yes`, `no`, `on`, and `off`, in any of the three casings.
  Returns an integer for decimal, `0x` hex, and leading-zero octal text.
  Returns a float for decimal and scientific text. Returns
  `{:unsupported_float, "infinity"}` or `{:unsupported_float, "NaN"}` for
  `.inf` and `.nan`. Any other text is returned unchanged. Does not raise.

  ## Examples

      iex> ASDF.YAML.Scalar.resolve_plain("on")
      true

      iex> ASDF.YAML.Scalar.resolve_plain("null")
      nil

      iex> ASDF.YAML.Scalar.resolve_plain("0x10")
      16

      iex> ASDF.YAML.Scalar.resolve_plain("010")
      8

      iex> ASDF.YAML.Scalar.resolve_plain("hello")
      "hello"

      iex> ASDF.YAML.Scalar.resolve_plain(".inf")
      {:unsupported_float, "infinity"}
  """
  @spec resolve_plain(String.t()) :: term()
  def resolve_plain(text) when text in @nulls, do: nil

  def resolve_plain(text) when is_map_key(@bools, text), do: Map.fetch!(@bools, text)

  def resolve_plain(text) do
    cond do
      inf?(text) -> {:unsupported_float, "infinity"}
      nan?(text) -> {:unsupported_float, "NaN"}
      Regex.match?(@hex, text) -> hex_int(text)
      Regex.match?(@octal, text) -> octal_int(text)
      Regex.match?(@decimal, text) -> String.to_integer(text)
      Regex.match?(@float, text) or Regex.match?(@float_exp, text) -> parse_float(text)
      true -> text
    end
  end

  @doc """
  Parses `text` that an explicit `!!int` tag claims is an integer.

  Accepts decimal, `0x` hex, and leading-zero octal text. Returns
  `{:ok, integer}` or `:error`. Does not raise.

  ## Examples

      iex> ASDF.YAML.Scalar.parse_int("0x10")
      {:ok, 16}

      iex> ASDF.YAML.Scalar.parse_int("010")
      {:ok, 8}

      iex> ASDF.YAML.Scalar.parse_int("nope")
      :error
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
  Parses `text` that an explicit `!!bool` tag claims is a boolean.

  Accepts `true`, `false`, `yes`, `no`, `on`, and `off`, in lower, title,
  or upper case. Returns `{:ok, boolean}` or `:error`. Does not raise.

  ## Examples

      iex> ASDF.YAML.Scalar.parse_bool("yes")
      {:ok, true}

      iex> ASDF.YAML.Scalar.parse_bool("OFF")
      {:ok, false}

      iex> ASDF.YAML.Scalar.parse_bool("nope")
      :error
  """
  @spec parse_bool(String.t()) :: {:ok, boolean()} | :error
  def parse_bool(text) when is_map_key(@bools, text), do: {:ok, Map.fetch!(@bools, text)}
  def parse_bool(_text), do: :error

  @doc """
  Parses `text` that an explicit `!!float` tag claims is a float.

  Returns `{:ok, float}` for decimal and scientific text. Returns
  `{:unsupported_float, "infinity"}` or `{:unsupported_float, "NaN"}` for
  `.inf` and `.nan`. Returns `:error` for other text. Does not raise.

  ## Examples

      iex> ASDF.YAML.Scalar.parse_float_text("1.5")
      {:ok, 1.5}

      iex> ASDF.YAML.Scalar.parse_float_text(".nan")
      {:unsupported_float, "NaN"}

      iex> ASDF.YAML.Scalar.parse_float_text("nope")
      :error
  """
  @spec parse_float_text(String.t()) :: {:ok, float()} | {:unsupported_float, String.t()} | :error
  def parse_float_text(text) do
    cond do
      inf?(text) -> {:unsupported_float, "infinity"}
      nan?(text) -> {:unsupported_float, "NaN"}
      Regex.match?(@float, text) or Regex.match?(@float_exp, text) -> {:ok, parse_float(text)}
      Regex.match?(@decimal, text) -> {:ok, String.to_integer(text) * 1.0}
      true -> :error
    end
  end

  defp inf?(text),
    do: text in [".inf", "+.inf", "-.inf", ".Inf", ".INF", "+.Inf", "-.Inf", "+.INF", "-.INF"]

  defp nan?(text), do: text in [".nan", ".NaN", ".NAN"]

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
