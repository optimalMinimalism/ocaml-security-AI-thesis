# Exception effects

Requires OCaml 5.x, Dune >= 3.8 and Yojson (for example: `opam install dune yojson`). Build with `dune build` and run:

```sh
dune exec ./main.exe < example.json
```

The input is a JSON object with `exceptions`, an array of distinct exception names, and `procedures`, an array of objects. Each procedure has a distinct `name`, a `body`, and optionally `declared`, an array of exception names. Names are case-sensitive. Duplicate names in `declared` are treated as a single name.

Every expression is an object with a `type` field and the following additional fields:

- `noop`: none.
- `raise`: `name`, an exception name.
- `call`: `procedure`, a procedure name.
- `sequence` and `choice`: `children`, an array of expressions. Both have the union of all child effects, including children following a raise.
- `handle`: `body`, an expression, and `handlers`, an array of objects with `name` (exception name) and `body` (expression). Handler names within one handle must be distinct. A handler runs only if its exception is in the protected body's effect. Its own effects propagate outward and are not caught by sibling handlers.

All referenced names must exist in the catalog or procedure list. Invalid references and duplicate catalog, procedure, or handler names cause an error on stderr and a nonzero exit status.

The output is an array sorted by procedure name. Each object has `name` and `inferred`. If `declared` was present, it also has `undeclared` (inferred minus declared) and `declared_not_inferred` (declared minus inferred). All exception arrays are sorted and contain no duplicates. The library interface is `Exception_effects.analyze : program -> report`; declarations never affect inference. The implementation iterates from empty sets to the least fixed point.

`example.json` and `example-output.json` show two mutually recursive procedures. The handler in `a` converts `E` to `F`; an outer handler, if present, could catch `F`.
