# Thermal cycle controller

Requires OCaml 5.x and Dune 3.x. No external OCaml libraries are needed; the implementation uses only the standard library.

Run the executable example with:

```sh
dune exec ./example.exe
```

The controller is immutable: retain the new state returned by `step`. Probe readings are timestamped at the current logical tick. Phase indices are zero-based. Snapshot phase, substate and reference are present only while active; the final counters remain visible after completion. Events describe transitions in execution order; starting a cycle also emits the initial Ramp substate event. A phase transition emits its completion followed by the new Ramp event.

The example demonstrates probe expiry, an overlapping operator pause, recovery from holding to stabilization, and completion of two phases.
