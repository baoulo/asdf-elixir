# Release checklist

Version 0.1.0 is unpublished. Do not run `mix hex.publish`. Do not push unless the release decision says so.

## Before a tag

- `mix format --check-formatted`
- `mix credo --strict`
- `mix test`
- `mix test --cover`, and copy the total into `docs/stages/`
- `mix tutorials.check`
- `mix asdf.inspect test/fixtures/written_tree.asdf` prints versions and keys and does not decode a payload
- `docs/compatibility.md` still lists `bzp2`, external URLs, astronomy tags, streamed writes, and standard 1.6.0 as unsupported or not run
- Python asdf 6.0.0 comparison is either a recorded pass or still **not run**. Do not write "compatible with Python" from a skipped test
- `bench/read.exs` numbers in `docs/stages/stage-5.md` come from a run on a named machine. Do not invent a timing
- CHANGELOG entry matches the diff
- No `Co-authored-by` trailer

## Out of this release

- Hex publish
- Standard 1.6.0
- `bzp2` decode
- Opening `http`, `https`, or `file` URIs
- Astronomy, unit, time, and FITS schema execution
- Streamed block writes
- A Gnosis package dependency
