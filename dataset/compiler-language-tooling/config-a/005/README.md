# Incremental OCaml compiler

Requires OCaml 5.x and Dune >= 3.0. The implementation uses only the OCaml standard library; Dune is the build tool. No opam library dependencies are needed.

```
dune build
dune exec ./demo.exe
```

Minimal API usage:

```ocaml
open Incremental_compiler
let state, report = build empty [
  Set ("A", "export let x : int = 1");
  Set ("B", "import A\nexport let y : int = A.x + 2")
]
let state, next = build state [Set ("A", "export let x : int = 3")]
(* next.recompiled = ["A"]; next.reused = ["B"] *)
```

The demo checks initial compilation, a private change, an exported type change, removal, restoration, and an unchanged build. Removing A makes B fail because its explicit import is missing. A module importing B would instead be blocked. Restoring A recovers B from its retained source.

The four processing lists are disjoint: recompiled contains newly generated valid modules, reused contains cached valid modules, failed contains modules with their own errors, and blocked contains modules whose dependencies prevent successful compilation. Removed compares the previous and final source sets, including previously failed modules. Intermediate changes in one batch do not appear in the report.

Parsing, graph analysis, type checking and state management are separate sections/modules in incremental_compiler.ml. Every build parses sources and checks the graph. Successful semantic results are reused only when source text and structurally compared direct imported interfaces match. State values are immutable and can be retained for branching editing sessions.

Cycle membership is computed by reachability. Processing repeatedly chooses the lexicographically smallest module whose dependencies have been processed. Failed syntax/graph nodes are already terminal. Type checking uses unavailable imported types as unknown, while still diagnosing independently identifiable errors; such errors take priority over blocked status. Invalid modules retain their sources but have no current cache entry or artifact.

Integer literals must fit OCaml's int representation. Artifacts are symbolic instruction lists rather than evaluated values. Interfaces include only exported names, sorted lexicographically. Diagnostics use one-based source lines and line zero for module-wide conditions. Module names supplied by the application are assumed to satisfy the stated identifier contract.
