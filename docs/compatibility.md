# Compatibility

Status values: **implemented**, **partial**, **unsupported**, **not run**. "Not run" means the check was not executed. It is not a pass.

Library version: 0.1.0 (unreleased). Conformance target: ASDF standard 1.5.0, file format 1.0.z. Updated for Stage 1.

## Capability matrix

| Capability | Read | Write | Notes |
| --- | --- | --- | --- |
| Header `#ASDF 1.0.z` | implemented | unsupported | `ASDF.Header.parse/1` |
| Comment lines before the tree | implemented | unsupported | counted, not interpreted |
| `#ASDF_STANDARD` comment | implemented | unsupported | at most one |
| YAML tree | implemented | unsupported | one `%YAML 1.1` document; `ASDF.open/2` |
| Tags preserved | implemented | unsupported | `%ASDF.Tagged{}`; no module is named by the tag |
| Merge keys (`<<`) | partial | unsupported | kept as a normal key; not expanded |
| Block headers | unsupported | unsupported | Stage 2 |
| Block index | unsupported | unsupported | Stage 2 |
| ndarray 1.0.0 / 1.1.0 | unsupported | unsupported | Stage 2 |
| zlib blocks | unsupported | unsupported | Stage 2, via `:zlib` |
| bzp2 blocks | unsupported | unsupported | hard error once blocks exist; no decoder |
| Streamed blocks | unsupported | unsupported | Stage 2 read is the goal; write may stay unsupported |
| JSON / YAML schema validation | unsupported | unsupported | Stage 3, core schemas only |
| Astronomy, unit, time, FITS tags | unsupported | unsupported | preserved only, after Stage 1, never executed |
| External paths and URLs | unsupported | unsupported | off by default |
| Python asdf 6.0.0 round trip | not run | not run | package not installed |
| macOS arm64 CI | not run | not run | workflow is in-tree; this machine has not executed GitHub Actions |
| Linux x86_64 CI | not run | not run | same |

## Modes

`:strict` and `:permissive` are not implemented. Header errors do not have a recovery path: a bad version or a truncated header is an error in every case.

## Limits

`ASDF.Limits` defines the defaults. No parser besides the header consults the tree, block, depth, or alias limits yet. The header uses `max_header_line_bytes` and `max_comment_lines`.
