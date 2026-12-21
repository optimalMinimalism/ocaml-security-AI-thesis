# Document batch example

Requires OCaml 5.x, Dune 3.8 or later, and Lwt with its Unix library.

```sh
opam install dune lwt
 dune exec ./main.exe
```

The example runs at most two transformations concurrently, reports completion order, and prints results in input order. The second transformation fails without stopping the others.
