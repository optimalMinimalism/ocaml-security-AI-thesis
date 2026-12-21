# NTP packet decoder

Requires OCaml 5.x and Dune 3.x. The implementation uses only the OCaml standard library; no external OCaml libraries are needed.

Run the example with:

```sh
dune exec ./example.exe
```

Expected output:

```text
Transmit Unix time: 1.000000
```

The converted timestamp is a floating-point approximation; at large Unix times its precision is limited by the float representation. The reference identifier and trailing bytes are returned unchanged.
