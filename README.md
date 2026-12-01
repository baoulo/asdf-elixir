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
| Block headers, block index, zlib, lazy ndarray read | implemented |
| Core schema check (`ASDF.validate/1`) and opt-in tag handlers | implemented |
| Writer for YAML, blocks, zlib, and guarded relative paths | implemented |
| `mix asdf.inspect` | implemented; prints sizes, does not decode payloads |
| `bzp2`, external URLs, streamed writes, unit/time/FITS schemas, standard 1.6.0 | not implemented |

```elixir
{:ok, handle} = ASDF.open("example.asdf")
{:ok, info} = ASDF.info(handle)
{:ok, tree} = ASDF.tree(handle)
:ok = ASDF.close(handle)
```

`open/2` scans block headers and does not read payloads. `info.blocks_scanned` is true. `ASDF.blocks/1` returns the headers. An ndarray in the tree is an `%ASDF.Array{}`; `ASDF.read/2` returns that view and `ASDF.Array.to_list/1` is what decodes bytes. `bzp2` and external URIs are not read.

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

CI runs those checks on Linux x86_64 (OTP 27 and OTP 28) and macOS arm64 (OTP 27). Dialyzer is installed for local use and is not part of CI. `bench/read.exs` measures open and decode on the machine that runs it. The numbers from the Stage 5 run are in `docs/stages/stage-5.md`.

Python `asdf` 6.0.0 is the reference implementation named in the spec notes. It is not required for the tests that exist today.
