# Security

ASDF files are untrusted input. A hostile file can claim huge lengths, nest YAML until memory is exhausted, or point at another path.

This library is built to fail those cases with `{:error, %ASDF.Error{}}` instead of allocating from a length field or turning file text into atoms. External paths and URLs are not opened unless a later stage adds an explicit opt-in. The default is closed.

## Supported use

- Local files and in-memory binaries you are willing to parse under `ASDF.Limits`.
- File format 1.0.z only. Other header versions are rejected.

## Reporting

Open a private report with the maintainers of this repository. Include the file or a minimized byte string, the Elixir/OTP versions, and the error or crash. Do not send data you are not allowed to share. There is no public security contact address in this tree yet.

A crash on untrusted input is a bug even when the file is corrupt. Add the minimized input to the regression fixtures when you fix it.
