---
title: "Why Scientists Invented ASDF: Metadata Meets Binary Arrays"
abstract: "FITS stored tables and images. YAML stored trees. ASDF is the attempt to keep both in one file without giving up either."
stage: 5
status: draft
date: 2026-11-30
keywords: [asdf, yaml, fits, scientific-data]
prerequisites: []
reading_time: 12
library_version: unreleased
references:
  - https://www.asdf-format.org/projects/asdf-standard/en/latest/
  - https://www.asdf-format.org/projects/asdf-standard/en/latest/file_layout.html
---

# Why scientists invented ASDF

Astronomical files needed a header a person could read and an array a program could map. FITS did that with 80-byte cards and a following binary HDU. A tree of instruments, reductions, and history does not fit those cards well. Generic YAML can hold the tree and then falls over when the array is a gigabyte.

## On disk

An ASDF file is a text prefix plus optional binary blocks. The prefix starts with `#ASDF 1.0.0` so the whole prefix is still a YAML comment. The number on that line is the file-format version. This library reads `1.0.z` only. Diagram source: [file-layout.mmd](assets/file-layout.mmd).

```mermaid
flowchart LR
  header["#ASDF 1.0.z"] --> tree["YAML tree"]
  tree --> blocks["binary blocks"]
```

The standard version is a different number. It often appears as the comment `#ASDF_STANDARD 1.5.0`. That comment is not the header grammar. Standard 1.6.0 is not a conformance target of this library.

## What the standard requires, and what this code does

The file-layout chapter requires the `#ASDF` token, whitespace, an `x.y.z` version, and a newline. `ASDF.Header.parse/1` checks that line and the comment lines after it. Opening a whole file is `ASDF.open/2`, which then reads the tree and the block headers. This article only needs the header.

## Example

From the repository root, with this project on the code path:

```elixir
{:ok, header} = ASDF.Header.parse("#ASDF 1.0.0\n")
header.format_version
```

Observed on 2026-11-30:

```text
{1, 0, 0}
```

## What can go wrong

A file that begins with `ASDF 1.0.0` and no `#` is not an ASDF file.

```elixir
{:error, error} = ASDF.Header.parse("ASDF 1.0.0\n")
error.reason
```

Observed: `:not_asdf`. Rejecting it is the safe result: the rest of the library never treats arbitrary text as a tree.

A `2.0.0` file-format line is a different layout. `ASDF.Header.parse("#ASDF 2.0.0\n")` returns `reason: :unsupported_format_version`.

## Exercise

Change the version in the first snippet to `1.0.1` and confirm `format_version` is `{1, 0, 1}`. Then try `2.0.0` and name the reason atom.

## Links

- Specification: file layout, Header
- Module: `ASDF.Header`
- Matrix: [docs/compatibility.md](../docs/compatibility.md)
