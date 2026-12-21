# Pattern coverage

Requires OCaml 5.x and Dune 3.x. Only the OCaml standard library is used.

Run the example with:

```sh
dune exec ./main.exe
```

The equality clause covers `(False, False)` and `(True, True)`. The next clause is unreachable because `(True, True)` is already covered. The final clause covers `(False, True)`, leaving `(True, False)` missing.
