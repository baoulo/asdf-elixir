---
title: "Why Scientists Invented ASDF: Metadata Meets Binary Arrays"
abstract: "FITS stored tables and images. YAML stored trees. ASDF is the attempt to keep both in one file without giving up either."
stage: 0
status: outline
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

## Problem

Astronomical files needed a header a person could read and an array a program could map. FITS did that with 80-byte cards and a following binary HDU. Hierarchical metadata — a tree of instruments, reductions, and units — does not fit those cards well. Generic YAML can hold the tree and then falls over when the array is a gigabyte.

## On disk

An ASDF file is a text prefix plus optional binary blocks. The prefix starts with `#ASDF 1.0.0` so the whole prefix is still a YAML comment. Diagram source: `tutorials/assets/file-layout.mmd`.

## Standard versus this library

The standard requires the header token and a semantic file-format version. This library, at this stage, only checks that line. It does not open a dataset.

## Example

placeholder: replace in the final editorial pass with a short Elixir session that parses a header and prints `{1, 0, 0}`. The function that will be called is `ASDF.Header.parse/1`.

## What can go wrong

A file that begins with `ASDF 1.0.0` and no `#` is not an ASDF file. `ASDF.Header.parse/1` returns `reason: :not_asdf`. That is the check this stage actually runs.

## Exercise

placeholder: ask the reader to change the version to `2.0.0` and name the error reason.

## Links

- Specification: file layout, Header
- Module: `ASDF.Header`
