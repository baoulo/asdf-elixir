# ASDF for Elixir — Detailed Staged Implementation Prompt

**Project:** `asdf` (proposed Hex package; verify availability before reserving)  
**Elixir module:** `ASDF`  
**Subject:** Advanced Scientific Data Format  
**Prepared:** 2026-11-02  
**Status:** implementation instructions, not claims of implemented functionality.

> Paste this complete document into an implementation agent with access to the working repository. Keep it in `docs/IMPLEMENTATION_PROMPT.md` and check stage reports into `docs/stages/`.

## Goal and architectural decision

Build a secure, interoperable Elixir ASDF reader/writer for hierarchical scientific metadata and binary arrays. ASDF is the **Advanced Scientific Data Format**, not the unrelated Adaptable Seismic Data Format. Prefer standards-driven YAML parsing, explicit tags and schema validation, and lazy binary blocks; avoid naive YAML object construction or implicitly executing unknown extension types.

Create a library that can stand independently, with no mandatory dependence on the other proposed Elixir libraries (F3, FITS, ASDF, BAM, CRAM, VCF). Share patterns for `Source`, error structures and streaming, but extract a shared package only after demonstrated cross-project need. A genomics-specific common layer (BGZF, HTS indexes, alignment representations) may eventually be appropriate, provided its package boundary stays explicit and optional.

## Authoritative sources to read before coding

- Formal ASDF standard and core schemas: https://asdf-standard.readthedocs.io/
- Standards repository: https://github.com/asdf-format/asdf-standard
- Python reference implementation: https://github.com/asdf-format/asdf
- Python docs: https://asdf.readthedocs.io/

Document which sections of the standards are mandatory and which are extensions or interoperability conventions. Keep a specification-to-tests traceability table at `docs/spec-coverage.md`; include authoritative source URLs, test case ID, implemented feature and status. Consult reference software for behavior, but the written specification controls when they disagree.


## Execution contract for the coding agent

You are a principal Elixir/OTP and binary-format engineer. **Implement the code**, do not merely sketch a design. Work in independently verifiable stages; at the end of each stage produce running code, ExUnit tests, documentation, a changelog entry, and a brief stage report. Do not skip a stage to produce superficially broad support. Prefer an idiomatic small API over a one-to-one translation of foreign bindings.

### Non-negotiable engineering rules

1. Read the official specification(s) at the links in this prompt. Record the exact standard versions, the date/revision of upstream tools, and any ambiguity in `docs/specification-notes.md`. Verify that documentation has not changed since this prompt was authored (November 2026).
2. Audit existing Hex packages, pure-Elixir libraries, Rust crates, and authoritative reference implementations before adding dependencies. Respect licenses; pin revisions for compatibility fixtures. Do not claim features implemented merely because dependencies provide them.
3. Support macOS Apple Silicon (arm64) and Linux x86_64 in CI; run real integration tests on each when runners exist. If not available, mark checks **not run**, never passed.
4. Keep the public namespace concise, idiomatic, and consistent: `{:ok, value} | {:error, %...Error{}}`, bang variants where useful, `Enumerable` streams with bounded memory, and explicit resource lifecycle where needed. Never create atoms from untrusted file contents.
5. Keep parsing safe for hostile/corrupt inputs: integer overflow, bounds checks, offset validation, maximum allocation, recursion and field-count limits, decompression bombs, fuzzing, timeout/cancellation and informative errors. Provide strict and permissive modes with documented behavior, not silent recovery.
6. Prefer pure Elixir for metadata, parsing, orchestration and file access. Use Rustler only for demonstrably hard or computationally intensive portions, behind a minimal NIF boundary. Dirty schedulers do not make indefinite computations safe: bound work and permit cancellation. Where useful, consider a supervised Port as an isolation alternative and document the decision.
7. Separate raw on-disk values from interpreted scientific values. Preserve fidelity and unknown-but-valid fields for round trips. Protect precision, missing-data semantics, coordinate conventions and large integers.
8. Do not materialize full large inputs in memory just to implement streaming. Instrument memory allocation and throughput; establish baselines rather than inventing benchmark claims.
9. Maintain a capability matrix: read, write, stream, validate, index, compression, versions, extensions; distinguish native, delegated, experimental and unsupported. Release notes must describe compatibility limitations.
10. Never present a proposed example as working until it passes CI. Keep all documentation snippets executable as doctests or extracted example programs where practical.

### Standard public API conventions

- `open/2`, `close/1`, `info/1`, `metadata/1`, `stream/2`, `read/2`, `write/3` where the format permits. Format-specific functions and structs should be clear rather than forced to imitate an unsuitable common interface.
- A user can open a local file; streams are lazy and close resources on early termination; error values give format, file/offset or line, machine-readable reason and safe human explanation.
- Provide `Source`/`Sink` abstractions for local files and in-memory binaries first; later seekable-range readers and object storage, without binding the core API to a cloud SDK.
- Provide a CLI inspector (`mix ...` or escript) that reports metadata without decoding the whole dataset. Include an example of producing compact extracted context suitable for Gnosis integration, but do not make Gnosis a dependency.

### Repository baseline and CI

Create `mix.exs`, formatter, Credo/optional Dialyzer, ExUnit, StreamData or equivalent property testing, docs/ExDoc, GitHub Actions for supported runtimes, fixture licensing and provenance manifest, reproducible benchmark harness, README, CHANGELOG, SECURITY.md, CONTRIBUTING.md, and `docs/compatibility.md`. Use semantic versions; do not publish to Hex without explicit approval. Ensure all stages are committed separately. Use a test generator for both well-formed and adversarial byte streams. Record any feature intentionally deferred.

### Definition of done for every stage

- Working code with meaningful tests and measured coverage of the stage's key parsers/behaviors.
- At least one success fixture and one corrupted/truncated fixture; where relevant compare against an authoritative external reader/writer.
- Memory/CPU profiling for any new large-data operation; evidence that lazy iteration is actually lazy.
- Updated compatibility matrix, `CHANGELOG.md`, examples, and tutorials affected by the stage.
- Stage report: completed, tests executed and their results, unresolved issues, next-stage prerequisites; do not overstate success.

## Publication and tutorial program — mandatory parallel workstream

The tutorials are **part of the deliverable**, not optional post-release marketing. Create `tutorials/` with numbered source Markdown files, `tutorials/README.md` (series landing page), `tutorials/assets/` (source-based diagrams), `tutorials/fixtures/`, `tutorials/publication-plan.md`, and a build/check task validating code fragments and links.

**Editorial requirements for every article:** explain the problem before code; introduce the actual on-disk format and its historical context; distinguish standard requirements from implementation choices; provide a reproducible running example with outputs and a small redistributable fixture; include a diagram or clearly described layout; add a common failure case, limitations, performance implications, links to official specifications and the related source modules, and an end-to-end runnable exercise. Write for technical practitioners unfamiliar with the field; define specialist terminology precisely without simplifying it into errors. Use original prose, attribution and figure licensing. Never publish unsupported performance figures or claim comprehensive compliance before conformance tests pass.

Tutorials should read like a coherent technical essay series rather than autogenerated API documentation. Include `tutorials/editorial-style.md` prescribing concise, precise, curious, mildly skeptical prose with concrete technical examples, clear trade-offs and minimal hype. Do not invent first-person anecdotes. Draft article outlines in Stage 0, create complete drafts as relevant features land, and finish a publication-ready editorial pass in the final stage. Add front matter (title, abstract, stage/status, date, keywords, prerequisites, estimated reading time, tested library commit/tag, reference links) to each article. Keep all article drafts unpublished until separately approved.

### Final deliverables

A complete repository with code, tests, provenance-tagged fixtures, benchmarks, documentation, a numbered publishable tutorial series, an independent compatibility report, release checklist, and honest limitations. End with a concise inventory of which capabilities truly work and which require further work.


## Format-specific work stages

### Stage 0 — versioned specification audit

**Implementation objectives:** Record current ASDF standard/file header versions, YAML versions and supported tag/schema versions; map magic header, YAML tree, binary block descriptors, optional block index, external data references, compression and extension models. Inspect Python asdf reference fixtures. Choose dependency for restricted YAML handling and JSON Schema validation, verify exact semantics and licenses.

**Acceptance gate:** run stage-specific ExUnit tests, malformed-input cases, a golden fixture, and reference-implementation comparisons when applicable; update `docs/compatibility.md`, tutorials and release notes. No stage advances until failures and exclusions are documented.

### Stage 1 — header, tree and safe YAML metadata

**Implementation objectives:** Implement stream-safe detection and parsing of ASDF header, YAML document and tags with alias/anchor limits, nesting-depth and scalar-size limits, canonical representations, preservation of unknown tags and provenance. Represent tagged values explicitly, not as dynamically-instantiated modules. Implement `ASDF.open/2`, `ASDF.tree/1`, `ASDF.info/1`, `ASDF.blocks/1` and robust error context.

**Acceptance gate:** run stage-specific ExUnit tests, malformed-input cases, a golden fixture, and reference-implementation comparisons when applicable; update `docs/compatibility.md`, tutorials and release notes. No stage advances until failures and exclusions are documented.

### Stage 2 — binary block index and lazy arrays

**Implementation objectives:** Parse block headers, encoded sizes, checksums where applicable, compression identifiers, byte-order, shape/strides and datatype descriptor. Validate offsets, lengths and overlapping regions. Provide `ASDF.Array` with controlled materialization and lazy slicing; calculate byte sizes before allocating. Explain zero-copy limitations in the BEAM and avoid loading binary arrays for tree-only inspection.

**Acceptance gate:** run stage-specific ExUnit tests, malformed-input cases, a golden fixture, and reference-implementation comparisons when applicable; update `docs/compatibility.md`, tutorials and release notes. No stage advances until failures and exclusions are documented.

### Stage 3 — schemas, tags and extension registry

**Implementation objectives:** Implement or integrate JSON Schema validation to the standards-defined subset/semantics; map URI/versioned ASDF tags to known schemas; add explicit extension registry with opt-in trusted handlers and safe fallback for unknown tags. Validate trees without executable object reconstruction; diagnose schema resolution errors and cyclic/malicious references.

**Acceptance gate:** run stage-specific ExUnit tests, malformed-input cases, a golden fixture, and reference-implementation comparisons when applicable; update `docs/compatibility.md`, tutorials and release notes. No stage advances until failures and exclusions are documented.

### Stage 4 — writer and Python interoperability

**Implementation objectives:** Write canonical metadata and array blocks, preserve types and unknown tags where permitted, correctly maintain block references and index; implement external block strategies only with explicit path/network permission. Round-trip datasets with Python asdf, using differential tests for nested objects, scalar edge cases, ndarray slicing, endianness, compression, empty arrays and mixed tagged content.

**Acceptance gate:** run stage-specific ExUnit tests, malformed-input cases, a golden fixture, and reference-implementation comparisons when applicable; update `docs/compatibility.md`, tutorials and release notes. No stage advances until failures and exclusions are documented.

### Stage 5 — portability, optimization and publication

**Implementation objectives:** Benchmark metadata-only access, compressed/uncompressed array reads, selective slices and full writes. Test malformed YAML, decompression bombs, external path traversal, unsafe schema locations and invalid offset arithmetic. Add CLI inspection, optional object-store input layer, release checklist and completed tutorial series.

**Acceptance gate:** run stage-specific ExUnit tests, malformed-input cases, a golden fixture, and reference-implementation comparisons when applicable; update `docs/compatibility.md`, tutorials and release notes. No stage advances until failures and exclusions are documented.

## Format-specific technical hazards and test priorities

- Do not equate generic YAML parsing with ASDF conformance: typed tags, versioning and schemas are first-class.
- Unknown extension tags should have safe and lossless treatment rather than arbitrary runtime instantiation.
- External references require explicit trust boundaries and should be disabled by default.
- Python-only scientific object representations are not automatically portable to Elixir; clearly distinguish interoperable data from Python objects.
- Binary-block compression and index behavior must follow the selected standard revision, not recollection.

In addition to fixed fixtures, perform mutation fuzzing around length fields, offsets, endianness, compression structures, nesting, record boundaries, checksums, missing data and unknown extensions. Capture and minimize any discovered crashing input in the permanent regression corpus. For interoperability tests, document exact reference tool version and CLI arguments; capture expected results in portable text/JSON files rather than requiring remote services.

## Proposed API, subject to validation during Stage 0

```elixir
{:ok, handle} = ASDF.open("example.asdf")
{:ok, info} = ASDF.info(handle)
# Type-specific operations (images, records, arrays, variants, or alignments)
# are defined during Stage 0 and tested at each subsequent stage.
:ok = ASDF.close(handle)
```

Only include this skeleton in documentation as **proposed API** until implemented. Extend with format-specific, typed structs, function contracts, and tested examples. Where a format is primarily line-oriented, prefer `stream/2`; where it is structured into HDUs/blocks/containers, expose inspectable units and lazy value access.

## Tutorial series: publishable Markdown deliverables

Write complete drafts of these **nine original tutorials** in `tutorials/01-*.md` through `tutorials/09-*.md`:

1. **Why Scientists Invented ASDF: Metadata Meets Binary Arrays.** Include a conceptual figure, verified runnable Elixir sample, one validation exercise, and links to the source code and official specifications.
2. **Anatomy of an ASDF File: YAML Tree and Binary Blocks.** Include a conceptual figure, verified runnable Elixir sample, one validation exercise, and links to the source code and official specifications.
3. **Opening Your First ASDF Dataset with Elixir.** Include a conceptual figure, verified runnable Elixir sample, one validation exercise, and links to the source code and official specifications.
4. **Safe YAML, Tags, and JSON Schema Validation.** Include a conceptual figure, verified runnable Elixir sample, one validation exercise, and links to the source code and official specifications.
5. **Multidimensional Arrays, Shapes, Strides and Endianness.** Include a conceptual figure, verified runnable Elixir sample, one validation exercise, and links to the source code and official specifications.
6. **Extending ASDF without Executing Untrusted Content.** Include a conceptual figure, verified runnable Elixir sample, one validation exercise, and links to the source code and official specifications.
7. **Writing ASDF Files and Testing Against Python.** Include a conceptual figure, verified runnable Elixir sample, one validation exercise, and links to the source code and official specifications.
8. **Lazy Array Access and BEAM Memory.** Include a conceptual figure, verified runnable Elixir sample, one validation exercise, and links to the source code and official specifications.
9. **ASDF Versus FITS: Complementary Scientific Representations.** Include a conceptual figure, verified runnable Elixir sample, one validation exercise, and links to the source code and official specifications.

Each tutorial must contain a genuine runnable session (mix project, fixture generation or a vetted distributable sample), observed output, an explanation of what the parser actually did, cross-references to module/function names, and a short 'what can go wrong' section. Where tutorial code is impossible before a later implementation stage, commit the outline with a clearly marked placeholder and replace it before final release. Avoid unlicensed scientific images or patient data.

At the end generate `tutorials/series-introduction.md`, an index with article dependencies, a publication calendar as a suggested sequence (not a scheduled action), SEO-neutral short descriptions, citation list, and a checklist for technical review by someone familiar with the format. Do not publish automatically or represent drafts as externally reviewed.

## Required acceptance checklist before an initial release candidate

- [ ] Versioned standards and reference tools inventoried with links and license notes.
- [ ] Feature/format-version matrix accurate, tested and publicly visible.
- [ ] Parsing of corrupted, truncated, adversarial and large files fails safely.
- [ ] Strict I/O, bounded memory, early stream termination, resource cleanup, and explicit source/offset errors tested.
- [ ] Native/Port dependency strategy documented; CI tests arm64 macOS and Linux x86_64 where available.
- [ ] Round trips and differential comparisons against reference implementations executed and reported.
- [ ] Benchmarks reproducible with fixture size, hardware and tool versions stated.
- [ ] Hex/ExDoc README, guides, CHANGELOG, license, security and contributor documentation ready.
- [ ] Nine tutorial drafts complete, code snippets checked, internal links valid and permissions/provenance documented.
- [ ] Unsupported features and issues prominently listed; no unsupported conformance claims.

## Final coding-agent response format

Report (1) concrete files changed and commits by stage, (2) test commands/results, (3) compatibility coverage and remaining gaps, (4) measured performance and memory data, (5) tutorial draft inventory and tested snippets, (6) release blockers and next sensible stage. If the code or checks were not actually run, say so. Avoid claiming production readiness solely because the suite passes.
