# Thermal cycle

Requires OCaml 5.x and Dune 3.x. There are no external OCaml library dependencies; only the standard library is used.

Run the example with `dune exec ./example.exe`.

`step` returns a new immutable state, its snapshot and the events for that command. Failed commands leave the supplied state unchanged. Probe readings are timestamped at the current logical tick. Suspension reasons are reported in operator-then-probes order; suspension and resumption events reflect changes in the combined condition. Phase indices are zero-based. In the completed state, the final counters remain visible while phase and reference are absent.
