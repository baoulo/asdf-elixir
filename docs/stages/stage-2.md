# Stage 2 — blocks and lazy arrays

Status: completed for reading. Writing blocks is still unsupported.

## What landed

- `ASDF.Block.scan/4` walks headers from the first byte after the tree. The first magic may sit after padding. Later headers start at the previous block's `allocated_size`. `header_size` is obeyed. `used_size > allocated_size`, a size past EOF, and `data_size` above `max_block_bytes` are errors. The payload is not stored on the header struct.
- The optional `#ASDF BLOCK INDEX` is accepted only when its offsets are the scanned header offsets. `:strict` returns `reason: :invalid_block_index`. `:permissive` keeps the scan and appends an `%ASDF.Warning{}`.
- `bzp2` is `reason: :unsupported_compression`. zlib inflate uses `:zlib` and requires the output length to equal `data_size`.
- A streamed block consumes the rest of the file and does not take an index. Its `data_size` is still capped. That cap is a local rule: the spec says streamed size fields are ignored.
- `ASDF.NDArray` replaces `ndarray-1.0.0` and `ndarray-1.1.0` with `%ASDF.Array{}`. Other tags stay `%ASDF.Tagged{}`.
- `ASDF.read/2` walks the tree. `ASDF.Array.to_list/2` decodes. `ASDF.stream/2` yields axis-0 chunks from a second descriptor, so halting the stream does not close the handle.
- Uncompressed contiguous bytes are a `pread` of the computed range. There is no mmap. Non-negative non-contiguous strides read the bounding range and pick elements. Negative strides are `reason: :unsupported_stride`.
- `float32` and `float16` stay bit containers. `widen: true` converts. External URIs are not opened.
- The tree search reads in chunks and copies out only the document, so a multi-megabyte payload after `...` is not retained as the tree's parent binary.
- Tutorials 5 and 8 are drafts. The session output was produced by `mix run` on Elixir 1.18.4 / OTP 28.1.

## Tests executed

`mix test` and `mix test --cover` on Elixir 1.18.4 / OTP 28.1.

Result: 2 properties, 42 tests, 0 failures.

`mix credo --strict`: no issues.

Coverage from `mix test --cover`:

| Module | Coverage |
| --- | --- |
| ASDF.Reader | 77.61% |
| ASDF.Header | 78.41% |
| ASDF.Tree | 75.47% |
| ASDF.YAML | 71.36% |
| ASDF.Block | 66.49% |
| ASDF.Array | 60.63% |
| ASDF.Source | 56.25% |
| ASDF.NDArray | 50.00% |
| ASDF.Float16 | 45.83% |
| ASDF.YAML.Scalar | 43.90% |
| Total | 65.27% |

The total moved down from Stage 1's 69.34% because the new modules have untested branches (negative paths, float16 specials, several slice shapes). The figure is the suite that ran, not a target.

Memory: a file-backed 2,000,000 byte uint8 block was opened and `tree/1` / `read/2` were called without `to_list/1`. The parsing process's binary list stayed under 500,000 bytes. A separate `mix run` of the tutorial 8 snippet, after `garbage_collect/0`, grew by 216 bytes. That is the evidence. It is not a timing benchmark.

One good fixture: `test/fixtures/int32_block.asdf`. One corrupt fixture: `test/fixtures/truncated_block.asdf`.

## Not run

- GitHub Actions on Linux x86_64 and macOS arm64. The workflow is in the tree and has not been executed.
- Python asdf 6.0.0. Not installed. No oracle comparison.
- Dialyzer.
- Block writing. Stage 4.
- `bzp2` decode. Unsupported on purpose.

## Unresolved

- A line that is exactly `...` inside a YAML string still ends the tree.
- Checksum verification reads the whole used payload. A checksummed array is not a row-at-a-time `pread` until the MD5 has been computed.
- zlib streams inflate the whole block on the first chunk.
- `:validate` does not run a schema yet. `:allow_external` is stored and external URIs stay closed.
- Streamed writes are unsupported.

## Next stage

Stage 3 vendors the asdf-standard 1.5.0 core schemas, resolves local `$ref` only, and adds an opt-in registry. Unknown tags stay tagged.
