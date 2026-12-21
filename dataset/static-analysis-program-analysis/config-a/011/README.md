Requires OCaml 5.x and Dune 3.x. The implementation uses only the OCaml standard library; there are no external OCaml library dependencies.

Run `dune exec ./example.exe`. The entry branch becomes `jump choose`, `dead` is removed, and `x` is unknown at `join` because the two reachable predecessors assign different constants. The example prints all input and output states and the simplified program.
