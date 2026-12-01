defmodule ASDF.Info do
  @moduledoc """
  What `ASDF.info/1` can say without reading a block payload.

  `blocks_scanned` is true after `open/2` finishes the header scan.
  `block_count` is the number of block headers found. Payloads are not read.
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
