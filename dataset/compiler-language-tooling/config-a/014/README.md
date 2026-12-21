Requires OCaml 5.x and Dune 3.x; only the OCaml standard library is used.

Run: `dune exec ./main.exe`

Example output:

```text
a + b + c ^ d ^ e
Binary (+, Binary (+, Identifier a [0,1), Identifier b [4,5)) [0,5), Binary (^, Identifier c [8,9), Binary (^, Identifier d [12,13), Identifier e [16,17)) [12,17)) [8,17)) [0,17)
a < b < c
Error [6,7): Non-associative operators require parentheses
```

Offsets are byte offsets in the original string. Configuration errors have no source span.
