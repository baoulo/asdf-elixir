# Stage 1 — header, tree, and safe YAML

Status: completed for the tree. Blocks are still not scanned.

## What landed

- `ASDF.open/2`, `close/1`, `info/1`, `tree/1`, `metadata/1`, `blocks/1`.
- `ASDF.YAML` builds one YAML 1.1 document from `yamerl_parser` tokens. Tags stay on `%ASDF.Tagged{}`. No atom is created from a tag string (measured after a warmup parse).
- Limits: tree bytes, depth, node count, alias count, scalar bytes. Alias terms are shared. The alias count still caps a wide list of aliases.
- Mapping keys are booleans, integers, or strings. Duplicate keys fail in `:strict` and keep the last value, with a warning, in `:permissive`.
- Merge keys are not expanded.
- The handle is a process. `close/1` closes the descriptor. A later call returns `:closed`.
- `blocks/1` returns `[]` and `info.blocks_scanned` is false. That empty list is not a claim that the file has no blocks.
- Tutorials 2 and 3 are drafts. The session output was produced by `mix run` on Elixir 1.18.4 / OTP 28.1.

## Tests executed

`mix test` and `mix test --cover` on Elixir 1.18.4 / OTP 28.1.

Result: 2 properties, 26 tests, 0 failures.

`mix credo --strict`: no issues.

Coverage from `mix test --cover`:

| Module | Coverage |
| --- | --- |
| ASDF.Reader | 88.37% |
| ASDF.Header | 78.41% |
| ASDF.Tree | 72.50% |
| ASDF.YAML | 70.85% |
| ASDF.Source | 56.67% |
| ASDF.YAML.Scalar | 43.90% |
| ASDF | 41.18% |
| Total | 69.34% |

The lazy-read test writes a 2MB payload after a small tree. The parsing process's binary list grew by less than 500KB. That is the evidence that `tree/1` did not pull the payload in. It is not a benchmark.

## Not run

- GitHub Actions on Linux x86_64 and macOS arm64. The workflow is in the tree and has not been executed.
- Python asdf 6.0.0. Not installed.
- Block headers, checksums, compression. Stage 2.
- Dialyzer.

## Unresolved

- `ASDF.blocks/1` cannot yet tell a file with blocks from a file without them. Callers must read `blocks_scanned`.
- A line that is exactly `...` inside a YAML string ends the tree, because the file-layout chapter tells parsers to search for that marker. The writer in Stage 4 has to avoid emitting it raw.
- Sexagesimal YAML 1.1 integers (`1:20:30`) stay strings.
- `:validate` and `:allow_external` are stored and do nothing.

## Next stage

Stage 2 scans block headers from `body_offset`, checks the optional index, and adds lazy `ASDF.Array` values without reading a payload during `info/1`.
