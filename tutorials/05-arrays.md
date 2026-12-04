---
title: "Multidimensional Arrays, Shapes, Strides and Endianness"
abstract: "An ndarray tag says how to read a block. The block itself is only bytes."
stage: 2
status: draft
date: 2026-11-30
keywords: [ndarray, endianness, strides]
prerequisites: [02-anatomy.md]
reading_time: 16
library_version: unreleased
references:
  - https://www.asdf-format.org/projects/asdf-standard/en/latest/schemas/core.html
---

# Arrays

## Problem

`shape: [3]` and `datatype: int32` do not say where the bytes live or which byte is first. Those are `source` and `byteorder`. Reading the tag as if it already contained the numbers would hide a truncated block and a swapped endianness behind a normal list.

## On disk

`tutorials/fixtures/int32_block.asdf` is a one-block file written by this repository. The tree points at block 0. The block header is the magic `d3 42 4c 4b`, then `header_size`, flags, compression, three sizes, and an MD5 of the 12 payload bytes. The payload is three little-endian int32 values: 1, 2, 3. The block index is a YAML 1.1 list of the header's byte offset, and it matches the forward scan.

```mermaid
flowchart LR
  tree["ndarray tag in the tree"] --> header["block header"]
  header --> payload["payload bytes"]
  payload --> index["block index"]
```

Source: [ndarray-block.mmd](assets/ndarray-block.mmd).

## Standard versus this library

The ndarray schema stores `byteorder` as `big` or `little`. When the field is absent, this library reads big-endian. That is the schema default, applied here so a missing field is not an implicit little-endian machine choice.

`float64` becomes an Elixir float. `float32` and `float16` stay `%ASDF.Float32{}` and `%ASDF.Float16{}` unless `ASDF.Array.to_list/2` is called with `widen: true`. Widening is a conversion, and it is not the default view of the file.

`strides` are byte steps. `nil` means C order. Negative strides are `reason: :unsupported_stride`. Non-negative strides that are not C order are read by taking the bounding byte range and picking elements out of it.

## Example

```elixir
{:ok, handle} = ASDF.open("tutorials/fixtures/int32_block.asdf")
{:ok, array} = ASDF.read(handle, ["data"])
IO.inspect(array.shape)
IO.inspect(array.byteorder)
IO.inspect(array.source)
{:ok, values} = ASDF.Array.to_list(array)
IO.inspect(values)
{:ok, tail} = ASDF.Array.slice(array, [1..2])
IO.inspect(tail)
ASDF.close(handle)
```

Observed on Elixir 1.18.4 / OTP 28.1, library 0.1.0:

```text
[3]
:little
{:block, 0}
[1, 2, 3]
[2, 3]
```

`read/2` returned the view. `to_list/1` is what checked the MD5 and decoded the 12 bytes. The slice `1..2` is inclusive and stays inside that one contiguous row, so it is a `pread` of the last 8 bytes rather than a second copy of a larger parent.

## What can go wrong

A block whose header MD5 does not match the used bytes still opens. The header scan does not read the payload. `ASDF.Array.to_list/1` returns `reason: :checksum_mismatch` and no list. A partial list would hide which bytes failed the check.

`test/fixtures/truncated_block.asdf` announces a 48-byte header and then ends. `ASDF.open/1` returns `reason: :truncated_block`.

## Exercise

Copy the fixture, change `byteorder: little` to `byteorder: big`, and leave the payload bytes alone. `to_list/1` will not return `[1, 2, 3]`. Put the original byte order back and confirm the list returns.

## Links

- Specification: [core schemas](https://www.asdf-format.org/projects/asdf-standard/en/latest/schemas/core.html), file layout, Blocks
- Modules: `ASDF.Array`, `ASDF.Block`, `ASDF.NDArray`
