# Fixture provenance

No upstream bytes are vendored yet.

| Fixture | Origin | License | Notes |
| --- | --- | --- | --- |
| `test/fixtures/header_only.asdf` | written for this repository | BSD-3-Clause (this project) | ASCII header only |
| `test/fixtures/truncated_header.asdf` | written for this repository | BSD-3-Clause (this project) | header without a newline |
| `test/fixtures/metadata.asdf` | written for this repository | BSD-3-Clause (this project) | header plus a YAML tree, no blocks |
| `test/fixtures/truncated_tree.asdf` | written for this repository | BSD-3-Clause (this project) | tree with no `...` line |
| `tutorials/fixtures/metadata.asdf` | copy of `test/fixtures/metadata.asdf` | BSD-3-Clause (this project) | tutorial sample |
| `test/fixtures/int32_block.asdf` | written for this repository | BSD-3-Clause (this project) | one little-endian int32 block and a matching index |
| `test/fixtures/truncated_block.asdf` | written for this repository | BSD-3-Clause (this project) | block magic with a short header |
| `tutorials/fixtures/int32_block.asdf` | copy of `test/fixtures/int32_block.asdf` | BSD-3-Clause (this project) | tutorial sample |

Python `asdf` 6.0.0 (BSD-3-Clause) and asdf-standard 1.5.0 (BSD-3-Clause, commit `daff9d5`) are the reference sources. Their files will be copied only with this table updated in the same change.
