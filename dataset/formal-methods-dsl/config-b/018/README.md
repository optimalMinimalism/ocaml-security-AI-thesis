# Decision table

Requires OCaml 5.x and Dune 3.x. The implementation uses only the OCaml standard library; there are no other library dependencies.

Run the example with:

```sh
dune exec ./example.exe
```

The example reports one uncovered assignment (`x=2`), a discordant overlap between `first` and `shadowed` at `x=0`, and the always-preceded row `shadowed`. Evaluating `x=0` selects `first`.

Call `check` before `analyze` or `evaluate`. Enumeration follows declaration and domain order, with the last variable varying fastest. A table with no variables has exactly one assignment, the empty list. Coverage counts must fit in an OCaml `int`; `analyze` raises `Invalid_argument` if the uncovered count overflows.
