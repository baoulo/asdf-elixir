---
title: "Opening Your First ASDF Dataset with Elixir"
abstract: "Open a local file, read the header and the tree, and leave the arrays untouched."
stage: 1
status: outline
date: 2026-11-30
keywords: [asdf, elixir, io]
prerequisites: [02-anatomy.md]
reading_time: 12
library_version: unreleased
references:
  - https://www.asdf-format.org/projects/asdf-standard/en/latest/file_layout.html
---

# Opening a dataset

## Problem

`File.read!/1` pulls every block into the BEAM even when the caller wanted the instrument name. Opening has to mean "parse the text, index the blocks, do not inflate them."

## On disk

Same layout as article 2. This article is about the handle, not a new section of the file.

## Standard versus this library

The standard does not define an API. `ASDF.open/2`, `ASDF.info/1`, `ASDF.tree/1`, and `ASDF.close/1` are this library's names. They are not implemented yet.

## Example

placeholder: Stage 1 fills a session against `tutorials/fixtures/` and pastes the observed `info` map.

## What can go wrong

placeholder: opening the truncated header fixture returns `:truncated_header` and does not raise.

## Exercise

placeholder: open a file, call `info/1`, and close it. Confirm a second `tree/1` fails because the handle is closed.

## Links

- Modules: `ASDF`, `ASDF.Source`
