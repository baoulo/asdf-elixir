---
title: "Safe YAML, Tags, and JSON Schema Validation"
abstract: "ASDF is not 'whatever YAML library you already have.' Tags select schemas, and unknown tags stay as data."
stage: 3
status: outline
date: 2026-11-30
keywords: [yaml, json-schema, tags]
prerequisites: [03-opening.md]
reading_time: 16
library_version: unreleased
references:
  - https://www.asdf-format.org/projects/asdf-standard/en/latest/schemas.html
  - http://yaml.org/spec/1.1/
---

# Safe YAML and schemas

## Problem

A YAML constructor that turns a tag into a module name will execute an extension the file chose. ASDF requires the opposite for unknown tags: keep the tag, keep the value.

## On disk

`%TAG ! tag:stsci.edu:asdf/` makes `!core/asdf-1.1.0` the URI `tag:stsci.edu:asdf/core/asdf-1.1.0`. Schemas are YAML Schema draft-01, which is draft-04 plus annotation keywords.

## Standard versus this library

The standard does not require validation. This library will validate only when asked, and only against vendored core schemas. `$ref` to the network will be rejected.

## Example

placeholder: Stage 3 validates a small tree and shows an unresolved tag left as `%ASDF.Tagged{}`.

## What can go wrong

placeholder: an alias bomb is rejected on node or alias count before the constructor expands it into a large term. Shared aliases are the implementation choice; the cap is still required for a wide list of aliases.

## Exercise

placeholder: add a float as a mapping key and expect the subset error.

## Links

- Modules: `ASDF.YAML`, `ASDF.Schema`, `ASDF.Tagged`
