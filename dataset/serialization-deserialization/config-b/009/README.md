# Layout S-expression example

Requires OCaml 5.x, dune 3.x and sexplib. For example, install the dependencies with `opam install dune sexplib`, then run:

```sh
dune exec ./example.exe
```

The executable reads the version 1 example embedded in `example.ml`, including a nested split, and prints its version 2 encoding. Missing version 1 `open` fields default to `true`. Child indices in error paths are zero-based; for example, `Child 1; Field "axis"` identifies the axis of the second child. Invalid layouts passed to `encode` raise `Invalid_argument`.
