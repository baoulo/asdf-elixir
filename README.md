# ASDF

An Elixir reader and writer for the [Advanced Scientific Data Format](https://www.asdf-format.org/projects/asdf-standard/en/latest/).

This is the scientific format (`#ASDF` files with a YAML tree and binary blocks). It is not the [asdf](https://asdf-vm.com/) version manager, and it does not share that project's name on purpose beyond the format's own token.

The library is unpublished. Hex had no package named `asdf` when the name was checked on 2026-11-30. Do not publish it without an explicit decision to do so.

## What works

| Capability | Status |
| --- | --- |
| File-format header `#ASDF 1.0.z` | implemented |
| `#ASDF_STANDARD` comment | implemented |
| YAML tree, blocks, arrays, schemas, writer | not implemented |

`ASDF.Header.parse/1` returns `{:ok, header}` or `{:error, %ASDF.Error{}}`. The open/read/write API in the implementation prompt is still a proposal.

```elixir
{:ok, header} = ASDF.Header.parse("#ASDF 1.0.0\n#ASDF_STANDARD 1.5.0\n")
header.format_version
# {1, 0, 0}
```

## Conformance target

- ASDF standard **1.5.0** (asdf-standard tag `1.5.0`, 2026-02-05, commit `daff9d5`)
- File format **1.0.0** (any `1.0.z` patch uses that layout)
- Standard 1.6.0 is in progress and is not a conformance target

See `docs/specification-notes.md`, `docs/compatibility.md`, and `docs/spec-coverage.md`.

## Development

```shell
mix deps.get
mix test
mix credo --strict
mix format
```

CI runs those checks on Linux x86_64 (OTP 27 and OTP 28) and macOS arm64 (OTP 27). Dialyzer is installed for local use and is not part of CI. Benchmarks in `bench/read.exs` are not measured yet.

Python `asdf` 6.0.0 is the reference implementation named in the spec notes. It is not required for the tests that exist today.
