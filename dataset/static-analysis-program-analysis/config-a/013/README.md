Requires OCaml 5.x and Dune 3.x. No external OCaml libraries are needed.

Run the example with:

```sh
dune exec ./example.exe
```

The initial environment is an association list; the first binding of a name takes precedence. Type variable identifiers in an input scheme identify variables across schemes, except where explicitly quantified. AST node identifiers must be unique. `format_result` provides deterministic names shared across the principal type and all node types.
