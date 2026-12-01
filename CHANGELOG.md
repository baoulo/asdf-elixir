# Changelog

## 0.1.0 — unreleased

Not published to Hex.

### Added

- Project baseline: Mix, formatter, Credo, ExUnit, StreamData, ExDoc, Dialyzer (optional), Benchee harness, CI for Linux x86_64 and macOS arm64.
- `ASDF.open/2`, `ASDF.info/1`, `ASDF.tree/1`, and `ASDF.metadata/1` read the header and the YAML 1.1 tree without reading past the document end marker.
- Unknown tags are `%ASDF.Tagged{}`. Mapping keys are limited to booleans, integers, and strings. Alias count, depth, and scalar size are capped.
- `ASDF.Header.parse/1` for the `#ASDF 1.0.z` file-format line, following comment lines, and the optional `#ASDF_STANDARD` comment.
- `ASDF.Limits` bounds for later parsers. Crossing a limit is an error.
- Specification notes, a coverage table, and a compatibility matrix. Header recognition is the only implemented feature.
