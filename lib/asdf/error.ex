defmodule ASDF.Error do
  @moduledoc """
  Failure while reading or writing an ASDF file.

  `reason` is a stable atom. `message` is safe to show to a person.
  `source` is a path or `:binary`. `offset`, `line`, and `column` point at
  the input when the parser knows them.
  """

  defexception [
    :message,
    format: :asdf,
    source: nil,
    offset: nil,
    line: nil,
    column: nil,
    reason: :unknown
  ]

  @type t :: %__MODULE__{
          __exception__: true,
          message: String.t(),
          format: :asdf,
          source: term(),
          offset: non_neg_integer() | nil,
          line: pos_integer() | nil,
          column: non_neg_integer() | nil,
          reason: atom()
        }

  @doc """
  Builds `{:error, %ASDF.Error{}}` from fields.

  `message` is required.
  """
  @spec wrap(keyword()) :: {:error, t()}
  def wrap(attrs) when is_list(attrs) do
    {:error, struct!(__MODULE__, attrs)}
  end

  @impl true
  def message(%__MODULE__{message: message}) when is_binary(message), do: message
end
