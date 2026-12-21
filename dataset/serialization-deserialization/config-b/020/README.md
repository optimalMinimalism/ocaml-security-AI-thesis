# MIME viewer component

Requires OCaml 5.x, dune and the `base64` package. Install dependencies with `opam install dune base64`, then run `dune exec ./example.exe`.

The example serializes a message to represent an archived input, parses it, replaces its HTML leaf and prints the resulting MIME message. `Mime_message` performs no mail transport. Paths use zero-based child indices; an empty path identifies the root. Errors include the part path and processing phase.

This implementation accepts the specified MIME subset, not arbitrary Internet email. It rejects duplicate headers, unsupported dispositions and encodings, multipart preambles and epilogues, and non-UTF-8 text. Addresses are simple ASCII values without spaces or commas. Attachment and subject header values are ASCII.
