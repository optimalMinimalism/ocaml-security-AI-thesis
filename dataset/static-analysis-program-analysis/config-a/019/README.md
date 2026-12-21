# Exception effects

Requires OCaml 5.x, Dune 3.8 or later and Yojson. Install dependencies with `opam install . --deps-only`, then run `dune exec ./main.exe < example.json`. The report is written to standard output.

Input is an object with `exceptions` (an array of exception names) and `procedures` (an array of objects). A procedure has a unique `name`, a `body`, and optionally `declared`, an array of exception names. Names and references must exist in the catalog or procedure list. Handler names within one handle must be distinct.

Expression objects use these forms:

- `{"type":"noop"}`
- `{"type":"raise","name":"E"}`
- `{"type":"call","procedure":"p"}`
- `{"type":"sequence","children":[...]}`
- `{"type":"choice","children":[...]}`
- `{"type":"handle","body":EXPR,"handlers":[{"name":"E","body":EXPR}]}`

The output is an array sorted by procedure name. Each object has `name` and `inferred`; when `declared` was supplied, it also has `undeclared` and `declared_not_inferred`. All exception arrays are sorted and contain no duplicates. Input must satisfy the stated reference and uniqueness constraints.

For the included example, the output is:

```json
[{"name":"a","inferred":["F"],"undeclared":["F"],"declared_not_inferred":["E"]},{"name":"b","inferred":["E","F"]}]
```
