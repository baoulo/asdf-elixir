defmodule ASDF.Info do
  @moduledoc """
  What `ASDF.info/1` can say without reading a block payload.

  `blocks_scanned` is false until the block scanner runs. A nil `block_count`
  means the blocks were not counted. It does not mean the file has no blocks.
  """

  alias ASDF.Warning

  defstruct [
    :format_version,
    :standard_version,
    :tree_bytes,
    :block_count,
    :source,
    :mode,
    blocks_scanned: false,
    warnings: []
  ]

  @type version :: {non_neg_integer(), non_neg_integer(), non_neg_integer()}

  @type t :: %__MODULE__{
          format_version: version(),
          standard_version: version() | nil,
          tree_bytes: non_neg_integer(),
          block_count: non_neg_integer() | nil,
          source: String.t() | :binary,
          mode: :strict | :permissive,
          blocks_scanned: boolean(),
          warnings: [Warning.t()]
        }
end
