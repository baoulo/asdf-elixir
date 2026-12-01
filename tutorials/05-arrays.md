---
title: "Multidimensional Arrays, Shapes, Strides and Endianness"
abstract: "An ndarray tag says how to read a block. The block itself is only bytes."
stage: 2
status: outline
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

`shape: [2, 3]` and `datatype: float64` do not say where the bytes live, which byte is first, or whether row 1 is contiguous. Those are separate fields, and getting one wrong silently transposes the science.

## On disk

`source` is a block index. `byteorder` is `big` or `little`. `strides` are byte steps. `offset` skips into the block. Diagram of a 2×3 little-endian float64 added in Stage 2 under `tutorials/assets/`.

## Standard versus this library

The standard's float32 is IEEE binary32. Elixir's float is binary64. This library will not widen float32 unless the caller asks. That is our rule, recorded in the spec notes.

## Example

placeholder: Stage 2 materializes a 2×3 int32 array and prints the list.

## What can go wrong

placeholder: a checksum mismatch returns `:checksum_mismatch` and does not return a partial array.

## Exercise

placeholder: swap `byteorder` and show that the integers change.

## Links

- Modules: `ASDF.Array`, `ASDF.Block`
