Requires OCaml 5.x and Dune 3.x. The implementation uses only the OCaml standard library.

Run the example with:

```sh
dune exec ./example.exe
```

Samples are observations: continuous presence between events is inferred from successive samples, and deadlines are evaluated only on events. Invalid samples or decreasing timestamps raise `Invalid_argument` without changing the controller. `snapshot` returns the current commands with an empty transition list.
