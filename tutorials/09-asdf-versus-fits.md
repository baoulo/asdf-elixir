---
title: "ASDF Versus FITS: Complementary Scientific Representations"
abstract: "FITS is a sequence of header-data units. ASDF is a YAML tree that points at blocks. Neither replaces the other."
stage: 5
status: outline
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

## Problem

People ask which format to use. The useful answer is which structure they already have. A single image with keyword cards is a FITS file. A tree of mixed arrays, history, and tags is an ASDF file. Converting one into the other loses the part that did not fit.

## On disk

FITS: 2880-byte records, 80-byte cards, one primary header, optional extensions. ASDF: the layout in article 2. Diagram comparing the two added in the final pass as `tutorials/assets/asdf-and-fits.mmd`. This article does not implement a FITS reader.

## Standard versus this library

FITS is a different standard. This library will not parse it. The `fits` tag in the ASDF astronomy schema is unsupported here and, once tags are preserved, would remain a tagged mapping.

## Example

placeholder: final pass shows an ASDF tree that describes the same 2×2 integers a FITS writer would store, and stops there. No FITS bytes are decoded.

## What can go wrong

placeholder: treating `#ASDF` as a FITS card fails both grammars. Show the `:not_asdf` error on a buffer that starts with `SIMPLE  =`.

## Exercise

placeholder: list three fields that FITS puts in cards and ASDF puts in the tree, using a fixture this article ships.

## Links

- Specification: ASDF file layout; FITS standard (external)
- Module: `ASDF.Header`
