# WebSocket decoder

Requires OCaml 5.x and Dune 3.x; no external OCaml libraries are needed.

Run the example with:

```sh
dune exec ./example.exe
```

The decoder accepts masked and unmasked frames. It enforces minimal length encodings, but deliberately does not validate UTF-8 or close status codes. Errors report the start of the offending frame, except end-of-stream errors, which report the number of bytes received. A message-size overflow detected while assembling a continuation reports the offset immediately after that frame's payload.
