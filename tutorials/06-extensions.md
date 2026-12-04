---
title: "Extending ASDF without Executing Untrusted Content"
abstract: "A tag you do not know is still part of the file. A tag you trust is a handler you registered, not a string in the file."
stage: 3
status: draft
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

A file can name a type. It cannot name the code that builds that type. If the tag string were turned into a module, the file would choose what runs. The handler has to be registered by the program that trusts it.

## On disk

An unknown tag is a YAML tag on a mapping, a sequence, or a scalar. The bytes of the tag are the type name. They are stored as a string on `%ASDF.Tagged{}`.

```mermaid
flowchart LR
  tag["tag string"] --> registered{"handler registered?"}
  registered -->|yes| decode["module.decode/1"]
  registered -->|no| tagged["ASDF.Tagged"]
```

Source: [registry.mmd](assets/registry.mmd).

## Standard versus this library

The standard says an unknown tag is retained and must not fail the read. `ASDF.Registry.register/2` is this library's opt-in. With no registration, the tag stays `%ASDF.Tagged{}`, which is the identity behavior: the value is the value the YAML tree already had.

`ndarray-1.0.0` and `ndarray-1.1.0` are built into `ASDF.NDArray`. They are not plugins loaded from the file. Astronomy, unit, time, and FITS tags are not registered. They stay tagged.

## Example

```elixir
defmodule Note do
  defstruct [:text]
  def decode(text), do: {:ok, %__MODULE__{text: text}}
end

ASDF.Registry.register("tag:stsci.edu:asdf/core/note-1.0.0", Note)

noted = """
#ASDF 1.0.0
%YAML 1.1
%TAG ! tag:stsci.edu:asdf/
--- !core/note-1.0.0 kept
...
"""

{:ok, handle} = ASDF.open({:binary, noted})
{:ok, note} = ASDF.tree(handle)
IO.inspect(note)
ASDF.close(handle)

other = """
#ASDF 1.0.0
%YAML 1.1
%TAG ! tag:stsci.edu:asdf/
--- !core/still-unknown-1.0.0 plain
...
"""

{:ok, handle} = ASDF.open({:binary, other})
{:ok, tree} = ASDF.tree(handle)
IO.inspect(tree.__struct__)
IO.inspect(tree.tag)
ASDF.close(handle)
ASDF.Registry.unregister()
```

Observed on Elixir 1.18.4 / OTP 28.1, library 0.1.0:

```text
%Note{text: "kept"}
ASDF.Tagged
"tag:stsci.edu:asdf/core/still-unknown-1.0.0"
```

The second tag was not registered, so it stayed tagged. `unregister/0` removes every handler. A later open of the note file returns `%ASDF.Tagged{}` again.

## What can go wrong

A tag whose text looks like `Elixir.System` is still a string. The reader does not call `Module.concat/1` or `String.to_atom/1` on it. A regression test parses a unique tag, checks `:erlang.system_info(:atom_count)`, and confirms `:erlang.binary_to_existing_atom/1` raises for that string.

## Exercise

Register `Note` as above and open the note document. Call `ASDF.Registry.unregister/1` with that tag only, open the same bytes again, and confirm the tree is `%ASDF.Tagged{}` with the original tag string.

## Links

- Specification: [schemas](https://www.asdf-format.org/projects/asdf-standard/en/latest/schemas.html), tags
- Modules: `ASDF.Registry`, `ASDF.NDArray`, `ASDF.Tagged`
