---
title: "Lazy Array Access and BEAM Memory"
abstract: "A sub-binary shares its parent. A file does not. Lazy here means pread of a range you computed first."
stage: 2
status: draft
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

`ASDF.tree/1` has to return the ndarray node, and that node has to be cheap when the payload is not. The BEAM has no portable mmap of a file into a binary. A promise of zero-copy would describe a sub-binary of a binary you already hold, which is a different situation from a file on disk.

## On disk

The block header stores `allocated_size`, `used_size`, and `data_size` before any payload byte. The scanner records those integers and the payload offset. It does not `pread` the payload. `ASDF.Array.to_list/1` computes the byte length from the shape and the datatype, then reads that range. `ASDF.stream/2` opens a second descriptor and, for an uncompressed contiguous array, reads one axis-0 chunk at a time. Stopping the stream closes that second descriptor. The handle's descriptor stays open.

```mermaid
flowchart LR
  open["open, info, tree"] --> headers["headers only"]
  read["to_list or one stream chunk"] --> pread["pread of a computed range"]
```

Source: [lazy-pread.mmd](assets/lazy-pread.mmd).

A zlib block is the exception that has to be stated: inflate needs the uncompressed bytes, so the first chunk of a compressed stream inflates the block once, capped at `data_size`. An uncompressed stream does not do that.

## Standard versus this library

The standard's block index exists so a reader can jump to a header. This library still scans forward and accepts the index only when its offsets are the offsets the scan found. In `:strict` mode a mismatch is `reason: :invalid_block_index`. In `:permissive` mode the scan is kept and the handle records an `%ASDF.Warning{}`. A bad index is not used as a seek target.

`data_size` larger than `max_block_bytes` is `reason: :decompression_bomb` during the header scan, including a zlib block whose compressed bytes are small. The inflate is not started.

## Example

This builds a 2,000,000 byte uncompressed payload, opens it, and asks for the tree and the array view. It does not call `to_list/1`.

```elixir
big = :binary.copy(<<7>>, 2_000_000)
tree = """
#ASDF 1.0.0
%YAML 1.1
%TAG ! tag:stsci.edu:asdf/
--- !core/asdf-1.1.0
data: !core/ndarray-1.0.0
  source: 0
  datatype: uint8
  byteorder: little
  shape: [2000000]
...
"""
header = ASDF.Block.encode(used_size: 2_000_000, data_size: 2_000_000)
path = Path.join(System.tmp_dir!(), "asdf-tutorial-lazy.asdf")
File.write!(path, tree <> header <> big)
before =
  Process.info(self(), :binary)
  |> elem(1)
  |> Enum.reduce(0, fn
    {_, size, _}, acc -> acc + size
    {_, size}, acc -> acc + size
  end)

{:ok, handle} = ASDF.open(path)
{:ok, info} = ASDF.info(handle)
{:ok, _tree} = ASDF.tree(handle)
{:ok, view} = ASDF.read(handle, ["data"])
:erlang.garbage_collect()
grown =
  Process.info(self(), :binary)
  |> elem(1)
  |> Enum.reduce(0, fn
    {_, size, _}, acc -> acc + size
    {_, size}, acc -> acc + size
  end)

IO.inspect(info.block_count)
IO.inspect(view.source)
IO.inspect(grown - before)
ASDF.close(handle)
File.rm!(path)
```

Observed on Elixir 1.18.4 / OTP 28.1, library 0.1.0, after `garbage_collect/0`:

```text
1
{:block, 0}
216
```

The payload is 2,000,000 bytes. The process's binary list grew by 216 bytes. The suite's regression test uses the same shape of file and asserts growth under 500,000 bytes without treating that bound as a benchmark. Hardware was this development machine; the number is a memory observation, not a timing result.

## What can go wrong

A zlib header whose `data_size` is above `limits.max_block_bytes` fails in `open/2` with `reason: :decompression_bomb`. The used bytes stay on disk. Inflate is not a way to discover the size; the header already declared it, and the declaration is the cap.

## Exercise

Build the file above with `shape: [2, 1000000]` and datatype `uint8`. `Enum.take(ASDF.stream!(handle, ["data"]), 1)` yields the first million bytes. Call `ASDF.tree/1` afterwards and confirm the handle is still open. `ASDF.close/1` then makes a later `tree/1` return `reason: :closed`.

## Links

- Specification: [file layout](https://www.asdf-format.org/projects/asdf-standard/en/latest/file_layout.html), Blocks
- Modules: `ASDF.Array`, `ASDF.Block`, `ASDF.Source`, `ASDF.Tree`
