# Regressions

`yamerl-flow-scalar.asdf` is one byte of `test/fixtures/int32_block.asdf` replaced so that `yamerl_parser` raised `:function_clause` inside `do_parse_flow_scalar/6`. Found by the mutation loop on 2026-11-30 (index 153, byte 23). `ASDF.YAML` now returns `{:error, %ASDF.Error{reason: :yaml_syntax}}` for that input. The file is the minimized crash, kept so the suite still opens it.

The property in `test/asdf/fuzz_test.exs` writes a new file here if a mutated input raises. A clean run adds nothing.
