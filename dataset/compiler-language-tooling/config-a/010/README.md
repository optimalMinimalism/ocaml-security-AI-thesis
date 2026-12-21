# Incremental compiler example

Requires OCaml 5.x and Dune 3.x. Only the OCaml standard library is used.

Run the demonstration with:

```sh
dune exec ./demo.exe
```

The API is declared in `incremental_compiler.mli`. `PUSH_INT` retains decimal literals as strings, so literals are not limited by the host integer size. A module with a missing direct import is reported as failed; modules that depend on it are blocked. The `recompiled` list records modules for which type checking was attempted, including modules whose type checking failed.
