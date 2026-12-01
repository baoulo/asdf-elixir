---
title: "Extending ASDF without Executing Untrusted Content"
abstract: "A tag you do not know is still part of the file. A tag you trust is a handler you registered, not a string in the file."
stage: 3
status: outline
date: 2026-11-30
keywords: [extensions, tags, security]
prerequisites: [04-safe-yaml-schema.md]
reading_time: 12
library_version: unreleased
references:
  - https://www.asdf-format.org/projects/asdf-standard/en/latest/schemas.html
---

# Extensions

## Problem

Python ASDF turns some tags into NumPy objects or astropy quantities. Those types do not exist here. Pretending they do is how a file picks code.

## On disk

An unknown tag is a YAML tag on an otherwise ordinary mapping, sequence, or scalar. The bytes of the tag are the type name.

## Standard versus this library

The standard says unknown tags are retained and must not fail the read. Registration of a handler is this library's opt-in. The default handler is identity.

## Example

placeholder: Stage 3 registers a handler for one private tag and shows that a second private tag stays `%ASDF.Tagged{}`.

## What can go wrong

placeholder: a tag containing `Elixir.System` is not a module. It is a string. The test shows the atom table did not grow.

## Exercise

placeholder: round-trip the unknown tag through the writer once Stage 4 exists, and confirm the URI is unchanged.

## Links

- Modules: `ASDF.Registry`, `ASDF.Tagged`
