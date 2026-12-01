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

Snippets that claim to run use a fenced `elixir` block. `mix tutorials.check` confirms fences are closed and relative links exist. It does not re-execute the snippet. Paste only output that `mix run` produced, and keep outline articles free of a fake result.

## Rights

Original prose only. Fixtures are generated here or listed in `priv/fixtures/PROVENANCE.md`. No patient data, no unlicensed sky images, no copied tutorial text from the Python docs.
