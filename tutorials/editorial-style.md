# Editorial style

These articles are for a programmer who can read Elixir and has not used ASDF. The tone is concise, precise, and mildly skeptical. State a trade-off when there is one. Do not invent a first-person anecdote, a benchmark, or a conformance claim.

## What every article does

- Name the problem before showing code.
- Describe the bytes on disk, then the Elixir term those bytes become.
- Separate a requirement of the ASDF standard from a choice this library made.
- Include one runnable example and the output that was actually observed. If the example cannot run yet, mark it `placeholder` and name the stage that replaces it.
- Include one diagram whose source is in `tutorials/assets/`. ASCII and Mermaid are the default. Do not add a photograph.
- Include one failure case: the input, the error reason, and why that failure is the safe one.
- Link the relevant source module and the specification chapter.
- End with an exercise that can be run from this repository.

## Words

Define a specialist term on first use in that article. "Tree" means the YAML document. "Block" means the binary chunk after the tree. "File format version" is the number on the `#ASDF` line. "Standard version" is the specification release, often on the `#ASDF_STANDARD` comment. Do not call this project a version manager.

Avoid "simply", "just", "robust", and "production-ready". If a feature is unsupported, say unsupported and point at `docs/compatibility.md`.

## Code

Snippets that claim to run use a fenced `elixir` block and are executed by `mix tutorials.check` once their article status is `draft` or `ready`. Outline articles are skipped. Do not paste a result that was not produced by the snippet.

## Rights

Original prose only. Fixtures are generated here or listed in `priv/fixtures/PROVENANCE.md`. No patient data, no unlicensed sky images, no copied tutorial text from the Python docs.
