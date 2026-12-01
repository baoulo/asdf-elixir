---
title: "ASDF Versus FITS: Complementary Scientific Representations"
abstract: "FITS is a sequence of header-data units. ASDF is a YAML tree that points at blocks. Neither replaces the other."
stage: 5
status: draft
date: 2026-11-30
keywords: [fits, asdf, astronomy]
prerequisites: [02-anatomy.md, 05-arrays.md]
reading_time: 14
library_version: unreleased
references:
  - https://fits.gsfc.nasa.gov/fits_standard.html
  - https://www.asdf-format.org/projects/asdf-standard/en/latest/
---

# ASDF and FITS

People ask which format to use. The useful answer is which structure they already have. A single image with keyword cards is a FITS file. A tree of mixed arrays, history, and tags is an ASDF file. Converting one into the other drops the part that did not fit.

## On disk

FITS stores 2880-byte records. Cards are 80 bytes. One primary header can be followed by extensions, and each extension has its own cards and its own array.

ASDF stores the layout in article 2: a `#ASDF` line, one YAML tree, then blocks the tree points at. Diagram: [asdf-and-fits.mmd](assets/asdf-and-fits.mmd).

```mermaid
flowchart LR
  fits["FITS cards then one array"] --> ints["the same integers"]
  asdf["ASDF tree pointing at a block"] --> ints
```

This article does not decode FITS. The `fits` tag in the ASDF core manifest is unsupported here. A tagged FITS mapping would stay `%ASDF.Tagged{}`. See [docs/compatibility.md](../docs/compatibility.md).

## What the standard requires, and what this code does

FITS is a different standard. Nothing in this repository parses it. ASDF standard 1.5.0 can mention FITS in a schema; that schema is not vendored, and the reader does not open FITS bytes.

## Example

`tutorials/fixtures/int32_block.asdf` holds three little-endian int32 values in one block. A FITS writer could store those same integers after a run of cards. This session only opens the ASDF side:

```elixir
path = "tutorials/fixtures/int32_block.asdf"
{:ok, handle} = ASDF.open(path)
{:ok, tree} = ASDF.tree(handle)
shape = tree.value["data"].shape
{:ok, values} = ASDF.Array.to_list(tree.value["data"])
ASDF.close(handle)
{shape, values}
```

Observed on 2026-11-30:

```text
{[3], [1, 2, 3]}
```

The tree tag was `tag:stsci.edu:asdf/core/asdf-1.1.0`. The array shape and the three integers are the ASDF representation. No FITS header was built and no FITS bytes were read.

## What can go wrong

A buffer that starts like a FITS primary header is not an ASDF file.

```elixir
{:error, error} = ASDF.Header.parse("SIMPLE  =                    T\n")
error.reason
```

Observed: `:not_asdf`. Treating `#ASDF` as a FITS card would fail the FITS grammar the same way. Each parser should reject the other format at the first line.

## Exercise

Open `tutorials/fixtures/metadata.asdf` and list three tree fields that a FITS file would have put in cards. The file's keys include `hello`, `count`, and the nested `software` name. Then confirm `ASDF.Header.parse/1` on a line that starts with `SIMPLE` is still `:not_asdf`.

## Links

- Specification: ASDF file layout; FITS standard (external)
- Module: `ASDF.Header`, `ASDF.Array`
- Matrix: [docs/compatibility.md](../docs/compatibility.md)
