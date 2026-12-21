# Event recorder

Requires OCaml 5.x and Dune 3.x. The implementation uses only the OCaml standard library; there are no external OCaml library dependencies.

Run the example with:

```sh
dune exec ./example.exe
```

The caller supplies events in acquisition order. `Trigger` and `Rearm` do not carry timestamps; their position in that order determines their effect. `snapshot` returns the current state, and `handle` returns the state after applying an event. Completed recordings returned to the caller remain immutable and valid after rearming; memory retained by callers is outside the recorder's N + M sample bound.
