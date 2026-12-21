# Incremental HTTP/1.1 response decoder

Requires OCaml 5.x and Dune 3.x. The decoder uses only the OCaml standard library; the example links the local `http_decoder` library.

Run the example with:

```sh
dune exec ./example.exe
```

Offsets count bytes from zero. Errors detected while validating a complete line or its framing are reported at the start of that line; unexpected bytes and EOF are reported at their absolute position. The decoder does not impose line or header size limits, so callers should enforce resource limits when processing untrusted peers.
