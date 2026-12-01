# ASDF

An Elixir reader and writer for the [Advanced Scientific Data Format](https://www.asdf-format.org/projects/asdf-standard/en/latest/).

This is the scientific format (`#ASDF` files with a YAML tree and binary blocks). It is not the [asdf](https://asdf-vm.com/) version manager, and it does not share that project's name on purpose beyond the format's own token.

The library is unpublished. Hex had no package named `asdf` when the name was checked on 2026-11-30. Do not publish it without an explicit decision to do so.

## What works

| Capability | Status |
| --- | --- |
| File-format header `#ASDF 1.0.z` | implemented |
| `#ASDF_STANDARD` comment | implemented |
| YAML 1.1 tree, tags kept as `%ASDF.Tagged{}` | implemented |
| Block headers, arrays, schemas, writer | not implemented |

```elixir
{:ok, handle} = ASDF.open("example.asdf")
{:ok, info} = ASDF.info(handle)
{:ok, tree} = ASDF.tree(handle)
:ok = ASDF.close(handle)
```

`info.blocks_scanned` is false. `ASDF.blocks/1` returns `[]` until the block scanner exists, and that empty list does not mean the file has no blocks. `ASDF.tree/1` does not read past the YAML `...` line.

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
