# Release checklist

A release is the tag `vX.Y.Z`. The tag must match `version` in `mix.exs`. Pushing that tag runs `.github/workflows/release.yml`: the test matrix, then Hex publish, then a GitHub release. The release notes are `docs/release-notes/release-notes-vX.Y.Z.md` when that file exists. Otherwise the workflow uses the newest `CHANGELOG.md` section.

The repository secret `HEX_API_KEY` must be set before the first publish. The workflow publishes only from `baoulo/asdf-elixir`.

## Before the tag

- `CHANGELOG.md` has a `## X.Y.Z` section, and that version is the one in `mix.exs`
- `docs/release-notes/release-notes-vX.Y.Z.md` is optional. When it is absent, the GitHub release uses the newest `CHANGELOG.md` section
- `docs/compatibility.md` still lists `bzp2`, external URLs, astronomy tags, streamed writes, and standard 1.6.0 as unsupported or not run
- Python asdf 6.0.0 is either a recorded pass or still **not run**. Do not write "compatible with Python" from a skipped test
- `mix format --check-formatted`
- `mix credo --strict`
- `mix test`
- `mix doctor`
- `mix docs --warnings-as-errors`
- No `Co-authored-by` trailer

## Tag

```shell
git tag v0.1.0
git push origin v0.1.0
```

Do not run `mix hex.publish` from a laptop once the workflow is the release path. A second publish of the same version is rejected by Hex.

## Out of this release

- Standard 1.6.0
- `bzp2` decode
- Opening `http`, `https`, or `file` URIs
- Astronomy, unit, time, and FITS schema execution
- Streamed block writes
- A Gnosis package dependency
