# Stage 5 — inspect, fuzz, benchmarks, tutorial close

Status: the inspect task, the fuzz property, and the tutorial checker are in the tree. Benchmarks below are one measured run. The library is still unpublished.

## What landed

- `mix asdf.inspect PATH` prints the file-format version, the `#ASDF_STANDARD` comment, top-level keys, and each block's compression and sizes. It does not decode payloads. The last line is one compact map. A caller could pass that map to a context tool such as Gnosis. The task does not depend on Gnosis and does not send the map anywhere.
- `ASDF.FuzzTest` flips bytes, truncates, and appends. The parser returns `{:ok, _}` or `{:error, %ASDF.Error{}}`. Halting `ASDF.stream/2` after one element leaves the caller's handle usable, and `Port.list/0` does not grow across the test.
- One minimized crash is `test/fixtures/regressions/yamerl-flow-scalar.asdf`: a single-byte change that made `yamerl_parser` raise `:function_clause`. `ASDF.YAML` now returns `reason: :yaml_syntax`.
- `mix tutorials.check` checks closed fences and relative links. Tutorials 1 and 9 and `tutorials/series-introduction.md` are drafts. `docs/release-checklist.md` is the tag gate.
- `bench/read.exs` runs Benchee. The numbers in this file are the output of that command. They are not copied into the script.

## Tests executed

`mix test` and `mix test --cover` on Elixir 1.18.4 / OTP 28.

Result: 3 properties, 56 tests, 0 failures.

`mix credo --strict`: no issues.

`mix tutorials.check`: 14 files, no missing links.

Coverage from `mix test --cover` on this run:

| Module | Coverage |
| --- | --- |
| ASDF.YAML | 74.00% |
| ASDF.Block | 71.65% |
| ASDF.Writer | 69.18% |
| Total | 68.54% |

One good fixture: `test/fixtures/int32_block.asdf` (292 bytes), opened by the inspect test. One corrupt fixture: `test/fixtures/regressions/yamerl-flow-scalar.asdf`.

`mix asdf.inspect` reads headers and the tree. It does not add a large-data path. The stream-halt test is the file-descriptor check for this stage.

## Benchmark

Command: `mix run bench/read.exs`. Benchee `time: 1`, `memory_time: 0` (no memory column).

| Field | Value |
| --- | --- |
| Fixture | `test/fixtures/int32_block.asdf` |
| Fixture bytes | 292 |
| Elixir | 1.18.4 |
| OTP | 28 |
| OS | Darwin arm64 |
| CPU | Apple M1 Max |

| Name | ips | average | deviation | median | 99th % |
| --- | --- | --- | --- | --- | --- |
| open info tree | 2.37 K | 421.47 μs | ±71.28% | 384.04 μs | 765.03 μs |
| open and to_list | 1.56 K | 642.27 μs | ±165.12% | 450.08 μs | 4908.02 μs |

The deviation is wide on a 292-byte file. This is not a large-array result.

## Not run

- Python asdf 6.0.0 comparisons. Still `:not_installed`.
- GitHub Actions on Linux x86_64 and macOS arm64.
- Dialyzer.
- `bzp2`, streamed writes, opening an external URL, astronomy / unit / time / FITS schemas, standard 1.6.0.

## Unresolved

The capability matrix in `docs/compatibility.md` is the conformance claim. Standard 1.6.0 stays unsupported. Do not publish to Hex from this stage.
