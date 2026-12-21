# Document batch example

Requires OCaml 5.x, Dune 3.x and Lwt with its Unix library. Install dependencies with `opam install dune lwt`, then run:

```sh
dune exec ./main.exe
```

The example runs transformations with different delays, including one that fails. Progress is printed as each document finishes; results are printed in input order.
