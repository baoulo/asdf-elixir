# Publication plan

Nothing in `tutorials/` is published. Drafts stay in the repository until a separate approval. This calendar is a suggested reading order, not a scheduled release.

| Order | Article | Depends on | Suggested after |
| --- | --- | --- | --- |
| 1 | Why scientists invented ASDF | none | Stage 0 outline, finished in the final pass |
| 2 | Anatomy of an ASDF file | 1 | Stage 1 tree parser |
| 3 | Opening a dataset | 2 | Stage 1 `ASDF.open/2` |
| 4 | Safe YAML, tags, and schemas | 3 | Stage 3 validation |
| 5 | Arrays, shapes, strides, endianness | 2 | Stage 2 |
| 6 | Extensions without executing tags | 4 | Stage 3 registry |
| 7 | Writing files and checking Python | 5, 6 | Stage 4 |
| 8 | Lazy arrays and BEAM memory | 5 | Stage 2 |
| 9 | ASDF and FITS | 2, 5 | final pass |

Review gate, for someone who already knows ASDF:

- The file-format version and the standard version are not confused.
- Unknown tags are retained.
- Examples match the code at the commit named in the front matter.
- No performance number appears without a machine, a fixture size, and a command.
- External references are described as off by default.
