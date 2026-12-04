# Fixture provenance

Core schemas are copied from asdf-standard 1.5.0. Everything else in the fixture table was written here.

Upstream for `priv/schemas/`:

- Repository: https://github.com/asdf-format/asdf-standard
- Tag: `1.5.0` (published 2026-02-05)
- Commit: `daff9d508edbc11653c617dc16fd40b1d651d7c0`
- License: BSD-3-Clause
- Paths: `resources/stable/schemas/stsci.edu/asdf/core/*.yaml`, `resources/stable/manifests/asdf-format.org/core/core-1.5.0.yaml`, `resources/stable/schemas/stsci.edu/yaml-schema/draft-01.yaml`
- Not copied: `resources/unstable/` (includes manifest `core-1.7.0`), and the unit, time, FITS, and WCS schema trees. `core-1.6.0` is in the same tag and requires standard 1.6.0, so it is not the manifest this library follows.

| Fixture | Origin | License | Notes |
| --- | --- | --- | --- |
| `test/fixtures/header_only.asdf` | written for this repository | BSD-3-Clause (this project) | ASCII header only |
| `test/fixtures/truncated_header.asdf` | written for this repository | BSD-3-Clause (this project) | header without a newline |
| `test/fixtures/metadata.asdf` | written for this repository | BSD-3-Clause (this project) | header plus a YAML tree, no blocks |
| `test/fixtures/truncated_tree.asdf` | written for this repository | BSD-3-Clause (this project) | tree with no `...` line |
| `tutorials/fixtures/metadata.asdf` | copy of `test/fixtures/metadata.asdf` | BSD-3-Clause (this project) | tutorial sample |
| `test/fixtures/written_tree.asdf` | written by `ASDF.write/3` in this repository | BSD-3-Clause (this project) | tree only, no blocks; the default test does not need Python |
| `tutorials/fixtures/written_tree.asdf` | copy of `test/fixtures/written_tree.asdf` | BSD-3-Clause (this project) | tutorial sample |
| `test/fixtures/int32_block.asdf` | written for this repository | BSD-3-Clause (this project) | one little-endian int32 block and a matching index |
| `test/fixtures/truncated_block.asdf` | written for this repository | BSD-3-Clause (this project) | block magic with a short header |
| `tutorials/fixtures/int32_block.asdf` | copy of `test/fixtures/int32_block.asdf` | BSD-3-Clause (this project) | tutorial sample |

Python `asdf` 6.0.0 (BSD-3-Clause) and asdf-standard 1.5.0 (BSD-3-Clause, commit `daff9d5`) are the reference sources. Their files will be copied only with this table updated in the same change.
