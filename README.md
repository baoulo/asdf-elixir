# ASDF (Advanced Scientific Data Format)

[![Hex.pm](https://img.shields.io/hexpm/v/asdf.svg)](https://hex.pm/packages/asdf)
[![Docs](https://img.shields.io/badge/docs-hexdocs-blue.svg)](https://hexdocs.pm/asdf)
[![CI](https://github.com/baoulo/asdf-elixir/actions/workflows/ci.yml/badge.svg)](https://github.com/baoulo/asdf-elixir/actions/workflows/ci.yml)
[![License](https://img.shields.io/github/license/baoulo/asdf-elixir)](https://github.com/baoulo/asdf-elixir/blob/main/LICENSE)

![Oak tree whose squirrels, labeled ASDF, carry Elixir bottles and scrolls](docs/asdf.jpeg)

The [Advanced Scientific Data Format](https://www.asdf-format.org/en/latest/overview.html) (ASDF, pronounced “Az-diff”) is an interchange format for scientific data. One file holds hierarchical metadata as YAML and array values in binary blocks. The metadata is text a person can read and edit. The arrays can be compressed, and a reader can map them rather than copy them. Schemas check that the content matches a declared model. The file format and the objects inside it are versioned, so an older file stays readable. The format is built on YAML 1.1, JSON Schema, and semantic versioning.

FITS has carried astronomical images and tables for decades, with metadata stored as a flat list of keywords. Newer observations need richer models: coordinates, units, provenance, and expressions that do not fit a keyword card. A text tree such as VOTable can hold that structure and cannot hold large binary arrays. HDF5 holds the arrays and is aimed at large-scale computation, and its metadata is a weak interchange format. ASDF is the hybrid: a structured, extensible header for exchange, and raw binary that loads quickly.

The file begins with the token `#ASDF`. This project is an implementation of that format. It is not the [asdf](https://asdf-vm.com/) version manager.

## When to use it

ASDF is for handing a data product from an instrument or a pipeline to a scientist, or from one scientist to another.

- The metadata is a tree: nested structures, units, coordinates, models, and history, in a form a person can open in an editor.
- The numbers are large enough to belong in binary blocks, optionally compressed, beside that tree.
- A schema should accept or reject the file, and a later revision of the schema should still open older files.
- New kinds of metadata will appear. The file layout stays fixed while tagged types and extension schemas carry the new content.

The same file is not tied to one language. The standard is the contract. Python is the reference implementation; other languages implement the same specification.

## When not to use it

ASDF is an interchange and delivery format. The specification does not try to be the file a distributed or high-performance job computes on. A layout aimed at parallel I/O can conflict with a file designed to be exchanged and archived. ASDF still carries the product into those environments. The calculation then uses whatever store the job wants.

## Who uses it

The [Space Telescope Science Institute](https://www.stsci.edu/) develops the standard.

- The James Webb Space Telescope calibration pipeline works from an ASDF-shaped model. World-coordinate information that does not fit FITS is stored as ASDF. Archive products are still distributed as FITS, and those FITS files carry the most accurate world-coordinate description in an ASDF extension. The pipeline can also read and write whole ASDF files.
- The Nancy Grace Roman Space Telescope uses ASDF as the format of its data products. Its calibration pipeline is built for those files.
- The Daniel K. Inouye Solar Telescope uses ASDF for the metadata of products that point at thousands of files, and for the world-coordinate description of the referenced data.
- The Vera C. Rubin Observatory uses ASDF to interchange world-coordinate information.

Astronomy is where the format started. The layout itself is ordinary scientific and engineering data: a described tree plus arrays. People outside astronomy use it for that.

The [overview](https://www.asdf-format.org/en/latest/overview.html) is the short account from the standard's authors.

## Read next

- [Quick Start](docs/quick-start.md) opens, reads, and writes one file.
- [Guide](docs/guide.md) covers the tree, arrays, validation, handlers, and errors.
- [Compatibility](docs/compatibility.md) lists what this version implements.
