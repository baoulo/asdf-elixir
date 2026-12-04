---
title: "Writing ASDF Files and Testing Against Python"
abstract: "A writer is done when Python asdf reads the file back, not when the Elixir tests agree with themselves."
stage: 4
status: draft
date: 2026-11-30
keywords: [writer, interoperability, python]
prerequisites: [05-arrays.md, 06-extensions.md]
reading_time: 14
library_version: unreleased
references:
  - https://asdf.readthedocs.io/
  - https://pypi.org/project/asdf/
---

# Writing and Python

## Problem

A reader that accepts its own output can share one mistake with the writer. The check that matters is a second implementation. The pinned one is Python asdf 6.0.0 (2026-10-19, commit `ab9944e`).

## On disk

`ASDF.write/3` emits `#ASDF 1.0.0`, one `#ASDF_STANDARD 1.5.0` comment, `%YAML 1.1`, and `%TAG ! tag:stsci.edu:asdf/`. A bare map becomes `!core/asdf-1.1.0`. Mapping keys are sorted so the bytes do not depend on map order. An `%ASDF.Array{}` with a datatype becomes a block: header, payload, MD5, then a block index. `byteorder` is the array's order. `compression: :zlib` stores a zlib payload and keeps `data_size` as the uncompressed length. Streamed blocks are not written.

An external ndarray path is emitted only with `allow_external: true` and `external_root`. The path has to be relative, it cannot contain a `..` segment, and `Path.expand/2` has to stay under that root. The writer does not open the path.

```mermaid
flowchart LR
  tree["Elixir tree"] --> writer["ASDF.write/3"]
  writer --> file["#ASDF 1.0.0 file"]
  file --> reader["ASDF.open/2"]
```

Source: [write-read.mmd](assets/write-read.mmd).

## Standard versus this library

The standard allows `bzp2` and streamed blocks. This writer does not emit either. Unknown tags are written as `!<uri>` so the string is still a string on the way back. Python asdf 6.0.0 is the oracle named in `test/support/python_asdf.exs`. On this machine `python3 -c "import asdf"` does not import that package, so the comparison was not run. The Elixir round trip below does not replace it.

## Example

`tutorials/fixtures/written_tree.asdf` was produced by `ASDF.write/3` in this repository.

```elixir
{:ok, handle} = ASDF.open("tutorials/fixtures/written_tree.asdf")
{:ok, tree} = ASDF.tree(handle)
IO.inspect(tree.tag)
IO.inspect(tree.value["hello"])
IO.inspect(tree.value["count"])
IO.inspect(tree.value["values"])
{:ok, info} = ASDF.info(handle)
IO.inspect(info.block_count)
ASDF.close(handle)
```

Observed on Elixir 1.18.4 / OTP 28.1, library 0.1.0:

```text
"tag:stsci.edu:asdf/core/asdf-1.1.0"
"world"
2
[1, 2]
0
```

## What can go wrong

```elixir
external = %ASDF.Array{
  datatype: {:int, 32, :signed},
  shape: [1],
  byteorder: :little,
  source: {:external, "nested/../../data.bin"},
  offset: 0,
  strides: nil,
  inline: nil,
  block: nil,
  io: nil
}

{:error, error} =
  ASDF.write(:binary, %{"data" => external}, allow_external: true, external_root: "/tmp")

IO.inspect(error.reason)
```

The reason is `:external_disabled`. `..` is refused before any file is created. A relative path such as `data.bin` with a real `external_root` is written as a URI and is still not opened on read.

## Exercise

Write `%{"hello" => "world"}` to a temporary path. Open it and read `hello`. Then write the same map with an `%ASDF.Array{}` of three little-endian int32 values under `"data"` and confirm `ASDF.Array.to_list/1` returns `[1, 2, 3]`.

## Links

- Python asdf 6.0.0: https://pypi.org/project/asdf/6.0.0/
- Modules: `ASDF.Writer`, `ASDF.Sink`, `ASDF.PythonASDF` in `test/support/python_asdf.exs`
