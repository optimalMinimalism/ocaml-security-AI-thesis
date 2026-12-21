# Incremental compiler

Requires OCaml 5.x and Dune 3.8 or later; no external libraries are used.

```sh
dune build
dune exec ./demo.exe
```

`Incremental_compiler.empty` creates a state; pass the returned state to the next `build`. Changes are applied in order. Reports sort names and diagnostics deterministically. `recompiled` includes modules whose type checking was attempted, whether it succeeded or failed; parse and graph failures are reported in `failed` without being counted as recompiled. The categories `recompiled`, `reused`, `blocked`, and `failed` can therefore overlap only for a type-checking failure. A directly missing import is a graph error on the importing module; its dependents are blocked. Only currently valid modules are cached and included in `artifacts`.

The demonstration changes a private definition, adds an export, removes the dependency, and restores it. Module names supplied by the application should follow the identifier grammar and must not be reserved words.
