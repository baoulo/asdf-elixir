# Contributing

## Setup

Elixir `~> 1.17` and OTP 27 or 28. This checkout pins Elixir 1.18.4 / OTP 28.1 in `.tool-versions` for asdf. CI also runs OTP 27.3.

```shell
mix deps.get
mix test
mix format
mix credo --strict
```

`mix dialyzer` is optional and is not required for a change to land. Do not treat a green Dialyzer run as evidence that a parser is safe.

## Rules that are easy to break

- Do not create atoms from bytes read out of a file.
- Do not allocate from a size field before checking it against `ASDF.Limits` and the file size.
- Do not follow an external path or URL unless the caller passed the explicit option for that call.
- Do not describe a feature as conforming if `docs/compatibility.md` does not list it as tested.
- Do not publish to Hex from a laptop, and do not push, unless the maintainer asked for that in the same request. A release is the tag `vX.Y.Z`, which runs `.github/workflows/release.yml`.
- Keep stage reports in `docs/stages/` honest about tests that were not run.

## Commits

One stage of the implementation prompt corresponds to one commit when the work is landing as that staged plan. Commit messages should say why the change exists. Do not add `Co-authored-by` trailers.

## Fixtures

Record upstream URL, commit, and license in `priv/fixtures/PROVENANCE.md` before adding a file you did not generate. Do not commit patient data or unlicensed scientific images.
