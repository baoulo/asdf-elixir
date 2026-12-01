---
title: "Safe YAML, Tags, and JSON Schema Validation"
abstract: "ASDF is not 'whatever YAML library you already have.' Tags select schemas, and unknown tags stay as data."
stage: 3
status: draft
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

A YAML constructor that turns a tag into a module name will run code the file chose. ASDF requires the opposite for a tag the reader does not know: keep the tag, keep the value, and do not fetch a schema to find out what the tag means.

## On disk

`%TAG ! tag:stsci.edu:asdf/` makes `!core/asdf-1.1.0` the URI `tag:stsci.edu:asdf/core/asdf-1.1.0`. The schema for that tag is a YAML document in the asdf-standard repository. Those documents use YAML Schema draft-01, which is JSON Schema draft-04 plus the annotation keywords `tag`, `propertyOrder`, `flowStyle`, `style`, and `examples`.

This repository vendors the core schemas from asdf-standard 1.5.0, commit `daff9d5`, under `priv/schemas/`. The manifest whose `asdf_standard_requirement` is 1.5.0 is `core-1.5.0`. `core-1.6.0` in the same commit requires standard 1.6.0. `core-1.7.0` is in `resources/unstable` and is not vendored. Unit, time, FITS, and WCS schemas are not vendored either.

```mermaid
flowchart LR
  tag["YAML tag string"] --> known{"vendored core schema?"}
  known -->|yes| draft4["draft-04 check"]
  known -->|no| tagged["ASDF.Tagged"]
```

Source: [schema-check.mmd](assets/schema-check.mmd).

## Standard versus this library

The standard does not require a reader to validate. `ASDF.validate/1` is the check, and `open/2` runs it when `validate: true`. The check uses `ex_json_schema` on the draft-04 vocabulary after the annotation keywords are removed. `$ref` is rewritten to an id inside `priv/schemas/`. An `http` or `https` target outside that set is `reason: :remote_ref` and is not fetched.

`ndarray-1.0.0` references itself. `ASDF.Schema.resolve/1` returns `reason: :cyclic_ref` for that id. A file that only contains an ndarray is not reported as a successful schema validation. Software, history, and the `asdf-1.1.0` root are checked.

A reference from `asdf-1.0.0` into FITS or WCS, and from `column-1.0.0` into unit, is replaced with a schema that accepts nothing. Those values are not treated as valid.

## Example

```elixir
{:ok, handle} = ASDF.open("tutorials/fixtures/metadata.asdf")
IO.inspect(ASDF.validate(handle))
ASDF.close(handle)

binary = """
#ASDF 1.0.0
%YAML 1.1
%TAG ! tag:stsci.edu:asdf/
--- !core/not-a-core-tag-9.9.9
value: 1
...
"""

{:error, error} = ASDF.open({:binary, binary}, validate: true)
IO.inspect(error.reason)
{:ok, handle} = ASDF.open({:binary, binary})
{:ok, tree} = ASDF.tree(handle)
IO.inspect(tree.tag)
ASDF.close(handle)
```

Observed on Elixir 1.18.4 / OTP 28.1, library 0.1.0:

```text
{:ok, []}
:unresolved_tag
"tag:stsci.edu:asdf/core/not-a-core-tag-9.9.9"
```

Without `validate: true`, the unknown tag is still a `%ASDF.Tagged{}`. The read succeeded. The validation is what refused it.

## What can go wrong

A `software-1.0.0` node with a name and no version fails `ASDF.validate/1` with `reason: :schema_mismatch`. The schema's `required` list is `name` and `version`. Dropping the version is the failure, and the tree is not rewritten to look valid.

## Exercise

Open the metadata fixture with `validate: true`. Remove `version` from the `custom` software node in a copy and validate again. The reason should be `:schema_mismatch`. Put the version back.

## Links

- Specification: [schemas](https://www.asdf-format.org/projects/asdf-standard/en/latest/schemas.html)
- Modules: `ASDF.Schema`, `ASDF.Schema.Refs`, `ASDF.Tagged`
