# Compatibility

Status values: **implemented**, **partial**, **unsupported**, **not run**. "Not run" means the check was not executed. It is not a pass.

Library version: 0.1.0 (unreleased). Conformance target: ASDF standard 1.5.0, file format 1.0.z. Updated for Stage 3.

## Capability matrix

| Capability | Read | Write | Notes |
| --- | --- | --- | --- |
| Header `#ASDF 1.0.z` | implemented | unsupported | `ASDF.Header.parse/1` |
| Comment lines before the tree | implemented | unsupported | counted, not interpreted |
| `#ASDF_STANDARD` comment | implemented | unsupported | at most one |
| YAML tree | implemented | unsupported | one `%YAML 1.1` document; `ASDF.open/2` |
| Tags preserved | implemented | unsupported | `%ASDF.Tagged{}`; no module is named by the tag |
| Merge keys (`<<`) | partial | unsupported | kept as a normal key; not expanded |
| Block headers | implemented | unsupported | magic, `header_size`, flags, sizes, optional MD5 |
| Block index | implemented | unsupported | must match the forward scan; permissive mode keeps the scan |
| ndarray 1.0.0 / 1.1.0 | implemented | unsupported | inline, block `source`, integer, float, bool, ascii, one-level records, complex |
| zlib blocks | implemented | unsupported | `:zlib`, capped at `data_size` |
| bzp2 blocks | unsupported | unsupported | `reason: :unsupported_compression` |
| Streamed blocks | partial | unsupported | read to EOF; write is unsupported |
| JSON / YAML schema validation | partial | unsupported | core schemas from commit `daff9d5`; draft-04 vocabulary; ndarray self-ref is `:cyclic_ref` |
| Registry of tag handlers | implemented | unsupported | opt-in `ASDF.Registry.register/2`; default leaves `%ASDF.Tagged{}` |
| Astronomy, unit, time, FITS tags | unsupported | unsupported | preserved only, never executed; their schemas are not vendored |
| External paths and URLs | partial | unsupported | the URI is kept; it is not opened (`:external_disabled`) |
| Python asdf 6.0.0 round trip | not run | not run | package not installed |
| macOS arm64 CI | not run | not run | workflow is in-tree; this machine has not executed GitHub Actions |
| Linux x86_64 CI | not run | not run | same |

## Modes

`:strict` is the default. `:permissive` has two recoveries: a duplicate YAML key keeps the last value and records a warning, and a block index that does not match the forward scan is discarded with a warning. Checksum failure, a bad offset, unknown compression, `bzp2`, and a truncated header stay errors in both modes.

## Limits

`ASDF.Limits` bounds the header, the tree, and block `data_size` / `used_size`. A `data_size` above `max_block_bytes` is `reason: :decompression_bomb` before inflate. The tree search reads the document in chunks and stops at the `...` line.
