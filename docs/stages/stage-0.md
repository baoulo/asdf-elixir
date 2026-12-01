# Stage 0 — versioned specification audit

Status: completed for the audit and the header parser. The rest of the library is intentionally absent.

## What landed

- Specification notes for standard 1.5.0, file format 1.0.z, YAML 1.1, yamerl 0.10.0, ex_json_schema 0.11.5, and Python asdf 6.0.0.
- `ASDF.Header.parse/1`, `ASDF.Limits`, `ASDF.Error`.
- Mix project, formatter, Credo, ExUnit, StreamData, ExDoc, optional Dialyzer, Benchee stub, GitHub Actions.
- Tutorial outlines 01–09, editorial style, publication plan.
- Compatibility matrix and spec-coverage table. Header recognition is the only implemented feature.

## Tests executed

Command: `mix test` and `mix test --cover` on Elixir 1.18.4 / OTP 28.1 (local).

Result: 2 properties, 14 tests, 0 failures.

Coverage from `mix test --cover`:

| Module | Coverage |
| --- | --- |
| ASDF | 100.00% |
| ASDF.Header | 77.27% |
| ASDF.Error | 66.67% |
| ASDF.Limits | 58.33% |
| Total | 75.00% |

`mix credo --strict`: no issues.

`mix format --check-formatted`: clean at commit time.

## Not run

- GitHub Actions on ubuntu-latest (x86_64) and macos-latest (arm64). The workflow file is in the tree. It has not been executed.
- Python asdf 6.0.0. Not installed. Oracle comparisons are not run.
- Dialyzer. Optional, not run.
- Benchmarks. `bench/read.exs` prints "not measured".

## Unresolved

- The YAML subset chapter's historical HTML URL returned 404. The mapping-key rule is taken from the standard text quoted in `docs/specification-notes.md`. Stage 1 still has to decide how yamerl treats merge keys.
- asdf-standard 1.5.0's changelog mentions core schemas 1.7.0. The manifest files inside that tag are not vendored yet. Stage 3 inventories them before claiming a list.
- `#ASDF_STANDARD` is a comment shown by the versioning chapter, not a field in the header EBNF. Duplicate comments are rejected by a local rule.

## Next stage

Stage 1 needs a token walker over `yamerl_parser` that keeps unknown tags as strings, caps depth and alias count, and refuses mapping keys that are not bool, int, or str. `ASDF.open/2` must not read block payloads.
