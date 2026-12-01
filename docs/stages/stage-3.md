# Stage 3 — schemas and registry

Status: completed for vendored core schemas and opt-in handlers. Unit, time, FITS, WCS, and astronomy schemas are not implemented.

## What landed

- `priv/schemas/stsci.edu/asdf/core/` holds the stable core schemas from asdf-standard tag `1.5.0`, commit `daff9d5`. Provenance is in `priv/fixtures/PROVENANCE.md`.
- The manifest with `asdf_standard_requirement: 1.5.0` is `core-1.5.0`. `core-1.6.0` in that commit requires standard 1.6.0. `core-1.7.0` is under `resources/unstable` and was not copied. `ndarray-1.1.0` and `integer-1.1.0` were copied because the reader already accepts those tags.
- Annotation keywords `tag`, `propertyOrder`, `flowStyle`, `style`, and `examples` are removed. `ex_json_schema` 0.11.5 checks the remaining draft-04 vocabulary.
- `ASDF.Schema.Refs` rewrites `$ref` to vendored ids. A seen-set makes a repeated id `reason: :cyclic_ref`. `http` and `https` targets outside the set are `reason: :remote_ref` and are not fetched. Refs into unit, FITS, and WCS are exclusions: the branch is a schema that accepts nothing.
- `ASDF.validate/1` checks known tags. Unknown tags are `reason: :unresolved_tag` in `:strict` mode and a warning in `:permissive` mode. `open/2` with `validate: true` runs the same check. Values stay `%ASDF.Tagged{}` unless a handler is registered.
- `ndarray-1.0.0` references itself. `ASDF.Schema.resolve/1` returns `:cyclic_ref`. Validation does not report that schema as expanded.
- `ASDF.Registry.register/2` is opt-in. The default is to leave the tagged value as it was parsed. ndarray interpretation stays built in.

## Tests executed

`mix test` and `mix test --cover` on Elixir 1.18.4 / OTP 28.1.

Result: 2 properties, 47 tests, 0 failures.

`mix credo --strict`: no issues.

Coverage from `mix test --cover`:

| Module | Coverage |
| --- | --- |
| ASDF.Schema.Refs | 87.50% |
| ASDF.Schema | 80.56% |
| ASDF.Registry | 83.33% |
| ASDF.Reader | 78.87% |
| Total | 67.58% |

One good fixture: `tutorials/fixtures/metadata.asdf` validates with `{:ok, []}`. One corrupt case: a `software-1.0.0` node without `version` returns `reason: :schema_mismatch`. No new large-data path was added. The block-payload memory bound from Stage 2 still holds; schema checks walk the tree, not block payloads.

## Not run

- GitHub Actions on Linux x86_64 and macOS arm64. The workflow is in the tree and has not been executed.
- Python asdf 6.0.0. Not installed.
- Dialyzer.
- Validation of ndarray, integer, and datatype schemas. Their self-references stop expansion.
- Unit, time, FITS, WCS, and astronomy schemas.

## Unresolved

- Draft-04 reads an `items` array as tuple validation. Some vendored schemas use a one-element `items` list for a sequence of one schema. Extra elements then follow draft-04 `additionalItems`, which defaults to allowing them. That is recorded here rather than rewritten into a different dialect.
- `:allow_external` is still stored and external URIs stay closed.

## Next stage

Stage 4 writes a canonical file and compares it with Python asdf 6.0.0 when that package is installed. If it is not installed, the oracle cases are not run.
