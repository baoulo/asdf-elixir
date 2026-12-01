---
title: "Lazy Array Access and BEAM Memory"
abstract: "A sub-binary shares its parent. A file does not. Lazy here means pread of a range you computed first."
stage: 2
status: outline
date: 2026-11-30
keywords: [beam, memory, ndarray]
prerequisites: [05-arrays.md]
reading_time: 14
library_version: unreleased
references:
  - https://www.asdf-format.org/projects/asdf-standard/en/latest/file_layout.html
---

# Lazy arrays

## Problem

Calling `tree/1` should not allocate the array. Calling `Enum.take(stream, 1)` should not allocate the rest of the rows. The BEAM has no portable mmap of a file into a binary, so "zero-copy" would be the wrong promise.

## On disk

The block header stores `allocated_size`, `used_size`, and `data_size` before the payload. A reader can skip `allocated_size` bytes without reading them.

## Standard versus this library

The standard allows the index so a reader can jump. We still check the magic at the offset. Skipping the check is how a bad index becomes an out-of-bounds read.

## Example

placeholder: Stage 2 builds a multi-megabyte block, calls `info/1`, and records `:binary` memory before and after.

## What can go wrong

placeholder: `data_size` above `max_block_bytes` fails before inflate. That is the decompression-bomb case.

## Exercise

placeholder: halt a stream after one chunk and show the duplicate file descriptor was closed.

## Links

- Modules: `ASDF.Array`, `ASDF.Source`
