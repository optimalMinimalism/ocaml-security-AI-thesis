# DHCPv4 example

Requires OCaml 5.x and Dune 3.x. The code uses only the OCaml standard library; there are no external OCaml library dependencies.

Run `dune exec ./main.exe`. The example prints the concatenated router list:

```text
192.0.2.1
192.0.2.2
```

The first router is in the main options area and the second is in the overloaded BOOTP file field. Error offsets are zero-based byte offsets into the input datagram. For a typed option with an incompatible concatenated length, the offset identifies its first occurrence.
