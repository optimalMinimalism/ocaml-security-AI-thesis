# Constant propagation

Requires OCaml 5.x and Dune 3.x. No external OCaml libraries are required; the implementation uses only the standard library.

Run the example with `dune exec ./example.exe`. Its output is:

```text
entry: in {condition=?, x=?, y=?}; out {condition=?, x=1, y=?}
dead: in unreachable; out unreachable
choose: in {condition=?, x=1, y=?}; out {condition=?, x=1, y=?}
left: in {condition=?, x=1, y=?}; out {condition=?, x=2, y=?}
right: in {condition=?, x=1, y=?}; out {condition=?, x=3, y=?}
merge: in {condition=?, x=?, y=?}; out {condition=?, x=?, y=?}
Unreachable: dead

Simplified program:
entry:
  x := 1
  jump choose
choose:
  if condition = 0 then left else right
left:
  x := 2
  jump merge
right:
  x := 3
  jump merge
merge:
  y := x + 1
  return y
```

The entry comparison is resolved, removing `dead`. Both successors of `choose` remain possible, so their differing values of `x` merge to unknown.
