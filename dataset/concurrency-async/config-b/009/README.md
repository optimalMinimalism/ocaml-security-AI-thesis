# Room

Requires OCaml 5.x, Dune 3.8 or later, and Lwt with `lwt.unix` (for example: `opam install dune lwt`).

Run the example with:

```sh
dune exec ./main.exe
```

All operations must run in the same Lwt domain. Callers must not cancel acquire promises.
