---
title: "Anatomy of an ASDF File: YAML Tree and Binary Blocks"
abstract: "The header is one line. The tree is one YAML 1.1 document. Blocks are length-prefixed binary chunks, and the index at the end is optional."
stage: 1
status: draft
date: 2026-11-30
keywords: [asdf, yaml, blocks]
prerequisites: [01-why-asdf.md]
reading_time: 15
library_version: unreleased
references:
  - https://www.asdf-format.org/projects/asdf-standard/en/latest/file_layout.html
---

# Anatomy of an ASDF file

A reader that treats the whole file as YAML stops being a YAML parser at the first block. The block magic byte `0xD3` is not UTF-8. A reader that treats the whole file as binary never sees that `hello: world` is a string and `yes` is a boolean.

## The bytes

The file-layout chapter requires this order:

1. `#ASDF 1.0.0` and a newline.
2. Optional comment lines, each starting with `#`. `#ASDF_STANDARD 1.5.0` is one of those comments. The versioning chapter uses it for the specification version. The header grammar does not require it.
3. One YAML 1.1 document, opened with `%YAML 1.1` and `---`, closed by a line that is `...`.
4. Zero or more blocks. Headers are scanned. Payloads stay unread until an array is decoded.
5. An optional block index, checked against those headers.

```mermaid
flowchart LR
  header["#ASDF 1.0.z"] --> comments["# comments"]
  comments --> tree["YAML 1.1 tree"]
  tree --> blocks["block headers"]
```

The source for that sketch is `tutorials/assets/file-layout.mmd`.

The tree in `tutorials/fixtures/metadata.asdf` is a mapping tagged `tag:stsci.edu:asdf/core/asdf-1.1.0`. The `%TAG` directive makes `!core/asdf-1.1.0` that URI. A nested `!core/software-1.0.0` stays a tagged mapping. This library does not turn the tag string into a module.

## What the standard requires, and what this code does

The standard says unknown tags are retained and must not fail the read. `ASDF.YAML` builds the tree from `yamerl_parser` tokens and stores the tag on `%ASDF.Tagged{tag, value}`. yamerl's own option for unrecognized tags drops the tag, so it is not used.

Mapping keys may only be booleans, integers, or strings. A float key is `{:error, %ASDF.Error{reason: :invalid_key}}`.

Merge keys (`<<`) are a YAML 1.1 feature the subset chapter we could retrieve does not mention. They stay as the key `"<<"`. They are not expanded. That is a choice, recorded in `docs/specification-notes.md`.

Aliases share the anchored term. A list of a thousand aliases is still rejected, because the list itself is large (`:too_many_aliases`).

## A file with no blocks

```elixir
{:ok, handle} = ASDF.open("tutorials/fixtures/metadata.asdf")
{:ok, info} = ASDF.info(handle)
{:ok, tree} = ASDF.tree(handle)
IO.inspect(info.format_version)
IO.inspect(info.standard_version)
IO.inspect(tree.tag)
IO.inspect(tree.value["hello"])
IO.inspect(tree.value["ok"])
ASDF.close(handle)
```

Observed on Elixir 1.18.4 / OTP 28.1, library 0.1.0, against that fixture:

```text
{1, 0, 0}
{1, 5, 0}
"tag:stsci.edu:asdf/core/asdf-1.1.0"
"world"
true
```

`yes` became `true`. The quoted string `"0.1.0"` in the software node stayed a string. `info.blocks_scanned` is `true` and `info.block_count` is `0`: this file's block scan found no headers. An empty `ASDF.blocks/1` list on a live handle is that count.

## What can go wrong

`test/fixtures/truncated_tree.asdf` has a header and a YAML document with no closing `...` line.

```elixir
{:error, %ASDF.Error{reason: :truncated_tree}} = ASDF.open("test/fixtures/truncated_tree.asdf")
```

The parser does not keep reading until it finds something that looks like YAML. The file-layout chapter says the document ends at that marker. A missing marker is a truncated tree.

## Exercise

Add a second root document to a copy of the fixture (`---` after the first `...`). `ASDF.open/1` should return `:multiple_documents`. Then put the key `1.5` in the mapping and confirm the reason is `:invalid_key`.

## Links

- Specification: [file layout](https://www.asdf-format.org/projects/asdf-standard/en/latest/file_layout.html)
- Modules: `ASDF.Header`, `ASDF.Tree`, `ASDF.YAML`, `ASDF.Tagged`
