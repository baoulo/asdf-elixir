---
title: "Writing ASDF Files and Testing Against Python"
abstract: "A writer is done when Python asdf reads the file back, not when the Elixir tests agree with themselves."
stage: 4
status: outline
date: 2026-11-30
keywords: [writer, interoperability, python]
prerequisites: [05-arrays.md, 06-extensions.md]
reading_time: 14
library_version: unreleased
references:
  - https://asdf.readthedocs.io/
  - https://pypi.org/project/asdf/
---

# Writing and Python

## Problem

Two readers can share a bug. The check that matters is a second implementation. The pinned one is Python asdf 6.0.0.

## On disk

The writer must emit `%YAML 1.1`, one document, explicit core tags, block headers whose `header_size` matches the bytes written, and an index whose first offset is the first magic.

## Standard versus this library

External block paths are a spec feature. This library will write one only when `allow_external: true` and the path stays under a root the caller passed. The default write is a single file.

## Example

placeholder: Stage 4 writes an array, runs Python when it is installed, and pastes both trees. If Python is absent the article says the comparison was not run.

## What can go wrong

placeholder: a path containing `..` is rejected before a file is created outside the root.

## Exercise

placeholder: change endianness, rewrite, and confirm the Python dtype byte order.

## Links

- Module: `ASDF.Writer`
- Reference: Python asdf 6.0.0
