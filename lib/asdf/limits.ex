defmodule ASDF.Limits do
  @moduledoc """
  Bounds for untrusted ASDF input.

  Every limit is a positive integer. Callers raise a single limit when they
  know a file is larger than the default. Nothing here is a silent cap:
  crossing a limit returns `{:error, %ASDF.Error{}}`.
  """

  defstruct max_tree_bytes: 16_777_216,
            max_block_bytes: 1_073_741_824,
            max_depth: 64,
            max_scalar_bytes: 1_048_576,
            max_aliases: 1_000,
            max_nodes: 100_000,
            max_blocks: 100_000,
            max_comment_lines: 128,
            max_header_line_bytes: 256

  @type t :: %__MODULE__{
          max_tree_bytes: pos_integer(),
          max_block_bytes: pos_integer(),
          max_depth: pos_integer(),
          max_scalar_bytes: pos_integer(),
          max_aliases: pos_integer(),
          max_nodes: pos_integer(),
          max_blocks: pos_integer(),
          max_comment_lines: pos_integer(),
          max_header_line_bytes: pos_integer()
        }

  @keys [
    :max_tree_bytes,
    :max_block_bytes,
    :max_depth,
    :max_scalar_bytes,
    :max_aliases,
    :max_nodes,
    :max_blocks,
    :max_comment_lines,
    :max_header_line_bytes
  ]

  @doc """
  Default bounds.
  """
  @spec default() :: t()
  def default, do: %__MODULE__{}

  @doc """
  Builds limits from keyword options.

  Unknown keys and non-positive integers are errors.
  """
  @spec new(keyword()) :: {:ok, t()} | {:error, ASDF.Error.t()}
  def new(opts \\ []) when is_list(opts) do
    with :ok <- validate(opts) do
      {:ok, struct!(%__MODULE__{}, opts)}
    end
  end

  @doc """
  Like `new/1`, but raises `ASDF.Error`.
  """
  @spec new!(keyword()) :: t()
  def new!(opts \\ []) do
    case new(opts) do
      {:ok, limits} -> limits
      {:error, %ASDF.Error{} = error} -> raise error
    end
  end

  defp validate(opts) do
    Enum.reduce_while(opts, :ok, fn
      {key, value}, :ok when key in @keys and is_integer(value) and value > 0 ->
        {:cont, :ok}

      {key, value}, :ok when key in @keys ->
        {:halt,
         ASDF.Error.wrap(
           reason: :invalid_limit,
           message: "limit #{key} must be a positive integer, got #{inspect(value)}"
         )}

      {key, _value}, :ok ->
        {:halt,
         ASDF.Error.wrap(
           reason: :unknown_limit,
           message: "unknown limit #{inspect(key)}"
         )}
    end)
  end
end
