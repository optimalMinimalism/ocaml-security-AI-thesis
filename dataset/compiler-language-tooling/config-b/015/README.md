# Type_session

Requires OCaml 5.x and Dune 3.x. Only the OCaml standard library is used; there are no other library dependencies.

Run the example with:

```sh
dune exec ./main.exe
```

The example declares a polymorphic identity, queries it at both `int` and `bool`, rejects self-application, shadows `id` with an integer, and undoes that declaration. Reports include the sorted visible globals after each command.

Source spans are caller-provided integer offsets; the module preserves them without imposing a particular offset convention. Diagnostic types use a shared canonical variable naming context for the two sides of the failed constraint. Query results are presented as generalized schemes for display only.
