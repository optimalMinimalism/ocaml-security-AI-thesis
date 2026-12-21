# Grammar analysis

Dependencies: OCaml 5.x and Dune 3.8 or later. The implementation uses only the OCaml standard library.

Run the demonstration with:

```sh
dune exec ./demo.exe
```

The example has the epsilon production `A -> ε` and two productions for `A` beginning with `a`. Expected output:

```text
Nullable: ["A", "S"]
FIRST(A): ["a"]
FIRST(S): ["a"]
FOLLOW(A): [<end>]
FOLLOW(S): [<end>]
Table:
  ("A", "a") -> [3, 4]
  ("A", <end>) -> [2]
  ("S", "a") -> [1]
  ("S", <end>) -> [1]
Conflicts:
  ("A", "a") -> [3, 4]
```

Nonterminals and terminals are distinct even when their names match. FIRST contains terminals only; nullability is separate. Table cells with no candidates are omitted. Terminal lookaheads sort by name before the distinct end-of-input marker. Structural errors are returned as strings, with the missing start diagnostic first, then missing referenced nonterminals by name, then duplicate IDs numerically. A missing start that is also referenced can produce both relevant diagnostics.
