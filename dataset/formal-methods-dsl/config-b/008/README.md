# Petri

Requires OCaml 5.x and Dune 3.x. The implementation uses only the OCaml standard library.

Run the minimal example with:

```sh
dune exec ./main.exe
```

Expected output:

```text
Path: finish
```

The example starts with `pending=1, done=0` and reaches `pending=0, done=1`. The public API and structured error types are documented by `petri.mli`. Node IDs and edge endpoints are integers; deadlocks lists node IDs. Source error offsets are zero-based byte offsets.
