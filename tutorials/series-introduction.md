---
title: "A Nine-Article Tour of an Elixir ASDF Library"
abstract: "What the series covers, what it refuses to claim, and the order to read it."
stage: 5
status: draft
date: 2026-11-30
keywords: [asdf, elixir]
prerequisites: []
reading_time: 6
library_version: unreleased
references:
  - https://www.asdf-format.org/projects/asdf-standard/en/latest/
---

# A nine-article tour

This series is about the scientific Advanced Scientific Data Format, standard 1.5.0, file format 1.0.0. It is not about the asdf version manager. The library in this repository is unpublished.

Each article has one runnable example, one failure, and one diagram. Status `draft` means the example was run and the article is not published. The capability matrix in [docs/compatibility.md](../docs/compatibility.md) is the list of what the code does. An article does not widen that list.

## Order

1. [Why ASDF exists](01-why-asdf.md), next to FITS and YAML.
2. [File anatomy](02-anatomy.md): header, tree, and the end marker.
3. [Opening a file](03-opening.md) and the difference between `info` and a payload read.
4. [Tags and schemas](04-safe-yaml-schema.md) and why an unknown tag stays data.
5. [Arrays](05-arrays.md): shape, byte order, and a block.
6. [Extensions](06-extensions.md): a handler is opt-in.
7. [Writing](07-writing-python.md) a canonical file, and the Python comparison that was not run.
8. [Large files](08-lazy-memory.md): `pread` of a computed range.
9. [ASDF and FITS](09-asdf-versus-fits.md) as two representations. No FITS parser.

## What stays unsupported

`bzp2` blocks, opening an external URL, astronomy and unit and time and FITS schemas, streamed writes, and standard 1.6.0. The matrix says unsupported or not run. A draft article does not override it.

`mix asdf.inspect PATH` prints versions, top-level keys, and block sizes. It does not decode payloads. The last line is a compact map a caller could hand to a context tool. The task does not depend on that tool.

## Check

`mix tutorials.check` confirms fences are closed and relative links resolve. It does not re-run the Elixir snippets. The output under each snippet is what `mix run` printed when the article was written.
