defmodule ASDF.Info do
  @moduledoc """
  What `ASDF.info/1` can say without reading a block payload.

  `blocks_scanned` is true after `open/2` finishes the header scan.
  `block_count` is the number of block headers found. Payloads are not read.
  `warnings` holds permissive-mode recoveries. Strict mode leaves it empty.

  ## Examples

      iex> bytes = ASDF.write!(:binary, %{"n" => 1})
      ...> handle = ASDF.open!({:binary, bytes})
      ...> info = ASDF.info!(handle)
      ...> ASDF.close(handle)
      ...> {info.format_version, info.standard_version, info.block_count, info.source,
      ...>  info.mode, info.blocks_scanned, info.warnings}
      {{1, 0, 0}, {1, 5, 0}, 0, :binary, :strict, true, []}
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

  @typedoc """
  A `major.minor.patch` triple parsed from `#ASDF` or `#ASDF_STANDARD`.
  """
  @type version :: {non_neg_integer(), non_neg_integer(), non_neg_integer()}

  @typedoc """
  Summary of one open file.

    * `:format_version` — the `#ASDF` version, a `version/0` triple
    * `:standard_version` — the `#ASDF_STANDARD` comment, or `nil`
    * `:tree_bytes` — bytes in the YAML document, including its newline
    * `:block_count` — number of block headers, or `nil` before a scan
    * `:source` — filesystem path, or `:binary`
    * `:mode` — `:strict` or `:permissive`
    * `:blocks_scanned` — `true` after `ASDF.open/2` finishes the scan
    * `:warnings` — permissive-mode recoveries
  """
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
