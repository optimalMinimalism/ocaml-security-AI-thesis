# Infix parser

Requires OCaml 5.x and Dune 3.x; no libraries beyond the OCaml standard library are needed. Run the example with:

```sh
dune exec ./main.exe
```

Example output:

```text
Input: a + b + c ^ d ^ 2
AST: Binary("+", Binary("+", Identifier("a")[0,1), Identifier("b")[4,5))[0,5), Binary("^", Identifier("c")[8,9), Binary("^", Identifier("d")[12,13), Integer("2")[16,17))[12,17))[8,17))[0,17)
Input: a < b < c
Error [6,7): Non-associative operators at the same precedence require parentheses
```

Offsets are byte offsets, with inclusive starts and exclusive ends. Parentheses extend the enclosed node's span. Operator table errors have no source span.
