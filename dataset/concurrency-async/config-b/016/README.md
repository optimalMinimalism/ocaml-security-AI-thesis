# Cycle barrier

Dependencies: OCaml 5.x, Dune 3.8 or later, and Lwt with `lwt.unix` (including its Unix dependencies).

For example, with opam:

```sh
opam install dune lwt
```

Run the example with:

```sh
dune exec ./example.exe
```

The first two arrivals pass generation 0; the third times out in generation 1. All calls to the barrier must run in the same Lwt event loop.
