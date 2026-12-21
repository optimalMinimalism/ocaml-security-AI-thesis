Requires OCaml 5.x and Dune 3.x; no external libraries are used.

Run the example with:

```sh
dune exec ./example.exe
```

The encoder state is mutable. Counts, position differences, and elapsed times used in calculations must fit in `int64`, as assumed by the interface's input contract.
