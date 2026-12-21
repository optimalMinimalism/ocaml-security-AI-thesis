# Reaching definitions

Requires OCaml 5.x, Dune 3.x and Yojson (`opam install dune yojson`). Build with `dune build` and run with `dune exec ./main.exe < example-input.json`.

Input is one JSON object with string `entry`, array of distinct string `parameters`, and array `blocks`. A block has a unique string `id`, an `instructions` array, and a `successors` array of block IDs. The entry and all successors must exist.

Expressions are encoded exactly as:

- Integer: `{"kind":"const","value":1}` (within the OCaml `int` range).
- Variable: `{"kind":"var","name":"x"}`.
- Binary operation: `{"kind":"binop","op":"add","left":EXPR,"right":EXPR}`; `op` is `add`, `sub`, or `mul`.

Instructions are `{"kind":"assign","target":"x","expr":EXPR}` and `{"kind":"eval","expr":EXPR}`. Assignment reads its expression before defining its target. All successors represent possible control-flow edges.

Output `blocks` contains only reachable blocks, sorted by ID. Each has `block`, `in`, and `out`. Definitions are `{"kind":"parameter","name":"p"}` or `{"kind":"assignment","block":"id","instruction":0}`. Definitions are sorted with parameters first by name, then assignments by block ID and instruction index. The entry's input includes parameter definitions as well as definitions arriving on any back edge.

Output `uses` is sorted by block ID and instruction index, then expression traversal (left before right). Each use has `block`, zero-based `instruction`, `path`, `variable`, and `definitions`. The path is empty for a root variable and otherwise consists of `left` and `right` steps from the expression root. An unresolved use has an empty `definitions` array. Unreachable blocks and their uses are omitted.

The included example branches to two assignments of `x`, then joins at an evaluation of `x`. Run it as above; its expected output is in `example-output.json`.
