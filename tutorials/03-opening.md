---
title: "Opening Your First ASDF Dataset with Elixir"
abstract: "Open a local file, read the header and the tree, and leave every byte after the tree on disk."
stage: 1
status: draft
date: 2026-11-30
keywords: [asdf, elixir, io]
prerequisites: [02-anatomy.md]
reading_time: 12
library_version: unreleased
references:
  - https://www.asdf-format.org/projects/asdf-standard/en/latest/file_layout.html
---

# Opening a dataset

`File.read!/1` pulls every block into the BEAM even when the caller wanted one string from the tree. Opening, in this library, means: parse the header, parse the tree, stop.

## What is held open

`ASDF.open/2` accepts a path or `{:binary, bytes}`. A path is read with `:file.pread/3`. The handle is a process that owns the descriptor. `ASDF.close/1` closes the descriptor and stops the process. A later `ASDF.tree/1` returns `reason: :closed`. Closing twice is `:ok`.

The tree is parsed during `open/2`. `tree/1` and `metadata/1` return that value. They do not go back to the file. `metadata/1` will be the place where ndarray nodes stay lazy once blocks exist. Today the two functions return the same term.

`:allow_external` and `:validate` are stored and not acted on. Nothing is fetched. No schema runs.

## Example

The fixture is the same file as in the previous article.

```elixir
{:ok, handle} = ASDF.open("tutorials/fixtures/metadata.asdf")
{:ok, info} = ASDF.info(handle)
{:ok, tree} = ASDF.tree(handle)
IO.inspect(info.blocks_scanned)
IO.inspect(tree.value["count"])
:ok = ASDF.close(handle)
{:error, error} = ASDF.tree(handle)
IO.inspect(error.reason)
```

Observed output:

```text
false
2
:closed
```

`count: 2` is an integer, not the string `"2"`. That is YAML 1.1 plain-scalar resolution, applied only to unquoted scalars.

## What the call does not do

After the `...` line the reader does not issue another `pread` for the rest of the file. A regression test writes a 2MB payload after a small tree and checks that the process's binary list did not grow by that payload. The BEAM still has no mmap of the file: the tree bytes that were pread are a copy. The payload is not.

## What can go wrong

A file that is only `#ASDF 1.0.0` with no newline:

```elixir
{:error, %ASDF.Error{reason: :truncated_header}} =
  ASDF.open({:binary, "#ASDF 1.0.0"})
```

A path that does not exist is `reason: :io`, and the message includes the path. The error struct's `source` field is that path or `:binary`.

## Limits

`ASDF.Limits` bounds the tree, the depth, the alias count, and the scalar size. They are not hints. Crossing one returns an error from `open/2` and the descriptor is closed.

```elixir
ASDF.open("tutorials/fixtures/metadata.asdf", limits: [max_tree_bytes: 32])
```

That file's tree is larger than 32 bytes, so the reason is `:tree_too_large`.

## Exercise

Open the fixture, call `info/1`, and write down `tree_bytes`. Truncate a copy so the `...` line is gone. Open the copy and record the reason. Close the successful handle and call `blocks/1`. The reason should be `:closed`, not an empty list: an empty list is what you get from a live handle, and it still means "not scanned".

## Links

- Modules: `ASDF`, `ASDF.Source`, `ASDF.Handle`, `ASDF.Info`, `ASDF.Limits`
- Specification: file layout, Tree
