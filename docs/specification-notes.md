# Specification notes

Recorded 2026-11-30. These notes are the audit, not a claim that the library implements the items below. The compatibility matrix says what the code actually does.

## Versions

| Item | Value | Source |
| --- | --- | --- |
| ASDF standard (stable) | 1.5.0, published 2026-02-05, git tag `1.5.0`, commit `daff9d5` | https://github.com/asdf-format/asdf-standard/releases/tag/1.5.0 |
| ASDF standard (in progress) | 1.6.0, not a conformance target | release index and versioning chapter |
| File format | 1.0.0. This library accepts any `1.0.z` patch and parses the 1.0.0 layout | https://www.asdf-format.org/projects/asdf-standard/en/latest/versioning.html |
| YAML | 1.1, directive `%YAML 1.1` required on a tree | file layout chapter |
| Python reference | asdf 6.0.0, 2026-10-19, commit `ab9944e`, BSD-3-Clause, requires Python >= 3.11 | https://pypi.org/project/asdf/ |
| yamerl | 0.10.0, 2022-01-28, BSD, latest Hex release | https://hex.pm/packages/yamerl |
| ex_json_schema | 0.11.5, MIT, JSON Schema draft-04 | https://hex.pm/packages/ex_json_schema |

Python `asdf` is not installed in this environment. Oracle comparisons are **not run**.

The Hex name `asdf` returned 404 on 2026-11-30. The name was not reserved and the package was not published.

Docs were re-fetched on 2026-11-30. The file-layout and versioning chapters used below were the current pages on that date. A historical `yaml_subset.html` URL returned 404. The subset rules below are taken from the YAML subset chapter of the ASDF standard text (the 1.0.3 PDF extract still matches the rule the current file-layout page points at) and from the versioning example.

## What is mandatory for a file

The file layout chapter requires this order:

1. Header: `#ASDF`, whitespace, semantic version, newline. The token is `#ASDF`.
2. Optional comment lines. Each begins with `#`.
3. Optional tree: UTF-8 YAML 1.1, exactly one document, `%YAML 1.1`, `---` and `...` each on their own line.
4. Zero or more blocks. Magic is the four bytes `d3 42 4c 4b`. `header_size` is the number of header bytes after the uint16 itself. Parsers must obey `header_size` and must not assume 48.
5. Optional block index, only when at least one block exists and the last block is not streamed. Header line is exactly `#ASDF BLOCK INDEX`.

A file with no blocks is also a YAML file because the header is a comment. A file with no tree is allowed (exploded form, or blocks immediately after the header and comments).

Block flags: `STREAMED` is bit `0x1`. Compression names defined by the spec are `zlib` and `bzp2`. Four zero bytes means uncompressed. The checksum is 16 bytes, MD5 of the used payload; all zeros means "do not check".

## Standard version comment

`#ASDF_STANDARD 1.5.0` is a comment line. The header EBNF does not mention it. The versioning chapter uses it as the place the specification version is written, and current Python asdf writes the same comment. This library parses one such comment when the rest of the line is a semantic version. A second one is an error. Absence is allowed; the standard version is then unknown until the tree is parsed.

## YAML subset

Normative restriction found in the subset chapter:

- Mapping keys are only bool, int, or str. Float, sequence, and mapping keys are not permitted.

Also from the surrounding chapters, and treated as normative for this library:

- Exactly one YAML document in the tree.
- YAML 1.1, not 1.2. yamerl 0.10.0 will parse 1.2 if the directive is missing or says 1.2. We will reject anything other than an explicit `%YAML 1.1`.
- Unknown tags must be kept. A parser must not fail a read only because a tag is unknown, and must not drop the tag.
- The `//` key is a human comment convention. Schemas and this library must not treat it as a control key.
- Comments inside the YAML document are not part of the data model. Our writer will not promise to preserve them.

The 1.0.3 subset chapter has no further numbered exclusions (no explicit ban list for merge keys, timestamps, or `!!binary`). Those features are recorded as **unspecified by the subset chapter we could retrieve**.

Stage 1 checked yamerl 0.10.0's token stream: a merge key is a scalar `"<<"` plus a value. This library does not expand it. Timestamps that are plain scalars stay strings, because the resolver only classifies null, bool, int, and float. An explicit `!!binary` node is base64-decoded. `!!str`, `!!int`, `!!float`, `!!bool`, and `!!null` are honored. Every other tag is `%ASDF.Tagged{}`.

yamerl emits anchors for flow collections after `collection_start`, with a column to the left of the `{`. The constructor attaches that anchor to the open collection. Block anchors arrive before the node and are applied to the next node.

## Tags and schemas

Core tags are versioned URIs under `tag:stsci.edu:asdf/`. The current schema index lists these core tags as the ones an implementation must support:

- `core/asdf-1.1.0`
- `core/complex-1.0.0`
- `core/datatype-1.0.0`
- `core/extension_metadata-1.0.0`
- `core/ndarray-1.1.0`
- `core/constant-1.0.0`
- `core/software-1.0.0`
- `core/history_entry-1.0.0`
- `core/integer-1.1.0`
- `core/externalarray-1.0.0`

Legacy tags that still appear in files, including `core/ndarray-1.0.0` and `core/integer-1.0.0`, have to be read. They are not a reason to reject a file.

The asdf-standard 1.5.0 changelog includes "Core schemas 1p7p0". The package version and the core manifest version are different numbers. The tag `1.5.0` commit `daff9d5` contains stable manifests `core-1.0.0` through `core-1.6.0` and an unstable `core-1.7.0`. The manifest whose `asdf_standard_requirement` is 1.5.0 is `core-1.5.0`. That is the one this library treats as the core set. `core-1.6.0` requires standard 1.6.0. `core-1.7.0` is not vendored. `ndarray-1.1.0` and `integer-1.1.0` are in the stable core directory of the same commit and are vendored because the reader already accepts those tags. Their schemas reference themselves, so `ASDF.Schema.resolve/1` returns `reason: :cyclic_ref` and validation does not claim those schemas were expanded.

Schemas use YAML Schema draft-01 (`http://stsci.edu/schemas/yaml-schema/draft-01`), described by the standard as a thin extension of JSON Schema draft-04. `ex_json_schema` covers draft-04 only. Annotation keywords (`tag`, `propertyOrder`, `flowStyle`, `style`, `examples`) will be stripped before validation. Keywords we do not map are exclusions, not successes. `$ref` will resolve only inside the vendored set.

## Dependency decisions

- **yamerl 0.10.0** for YAML 1.1 tokenization. `YamlElixir` is rejected: its default decoder drops tags and can create atoms. yamerl's `ignore_unrecognized_tags` also drops the tag, so Stage 1 will build the tree from `yamerl_parser` tokens and keep the tag string on `%ASDF.Tagged{}`.
- **ex_json_schema 0.11.5** for the draft-04 vocabulary. `glazer` and JSON Schema 2020-12 libraries are the wrong dialect and, in glazer's case, a NIF.
- **`:zlib`** for `zlib` blocks. **`bzp2` is unsupported** and will be a hard error. No Rustler and no Port: the heavy step is bounded inflate, which OTP already provides, and a stream stops when the caller halts.
- **StreamData** for generators. **Benchee** for the Stage 5 harness. **Credo** in CI. **Dialyzer** optional, not in CI.

## Ambiguities

- Whether every `1.0.z` patch is still the 1.0.0 layout. The versioning chapter says the file-format version changes only when the layout changes, and a patch release must be compatible. We accept `1.0.z` and still obey `header_size`.
- Whether `#ASDF_STANDARD` is mandatory. The EBNF does not require it. We do not either.
- The YAML subset chapter we could retrieve only restricts mapping keys. Later HTML pages that used to host the subset returned 404 on 2026-11-30.
- Float32 and float16 have no exact Elixir float. They will stay typed bit containers unless the caller asks for a widening conversion. This is an implementation rule, not a sentence in the file-layout chapter.
- External arrays and `$ref` URIs. The spec allows them. This library keeps the URI and does not open it. `ASDF.Array.to_list/1` returns `reason: :external_disabled`.
- An omitted ndarray `byteorder` is read as big-endian. That is the schema default, so a missing field is not the host's endianness.
- Streamed blocks: the spec says the size fields are ignored and the payload runs to EOF. This library still rejects a streamed `data_size` above `max_block_bytes` before reading. That cap is a local safety rule.
