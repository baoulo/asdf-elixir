---
title: "Anatomy of an ASDF File: YAML Tree and Binary Blocks"
abstract: "The header is one line. The tree is one YAML 1.1 document. Blocks are length-prefixed binary chunks, and the index at the end is optional."
stage: 1
status: outline
date: 2026-11-30
keywords: [asdf, yaml, blocks]
prerequisites: [01-why-asdf.md]
reading_time: 15
library_version: unreleased
references:
  - https://www.asdf-format.org/projects/asdf-standard/en/latest/file_layout.html
---

# Anatomy of an ASDF file

## Problem

A reader that treats the whole file as YAML will stop being a YAML parser at the first block, because the block magic byte `0xD3` is not UTF-8. A reader that treats the whole file as binary will miss the tree.

## On disk

Sections, in order: header, comments, tree, blocks, block index. The tree ends at a line that is `...`. Diagram: `tutorials/assets/file-layout.mmd`. A second diagram of the block header (magic, header_size, flags, compression, three sizes, checksum) is added when Stage 2 lands.

## Standard versus this library

The standard says the tree may be omitted and the index may be omitted. This library will scan blocks when the index is absent. That behavior is not implemented in the outline.

## Example

placeholder: Stage 1 replaces this with `ASDF.open/1` on a metadata-only fixture and `ASDF.tree/1`.

## What can go wrong

placeholder: a tree with no closing `...` returns a truncation error and does not read further bytes as YAML.

## Exercise

placeholder: delete the `...` line from the fixture and report the reason atom.

## Links

- Specification: file layout
- Modules: `ASDF.Header`, later `ASDF.Tree` and `ASDF.Block`
