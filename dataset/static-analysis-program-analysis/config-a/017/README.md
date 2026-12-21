# Available expressions

Requires OCaml 5.x, Dune 3.x and Yojson (`opam install dune yojson`). Run with `dune exec ./main.exe < example.json`.

Input is a JSON object with `entry` (string) and `blocks` (array). Each block has a string `id`, a `successors` array of block IDs, and an ordered `instructions` array. Instructions have one of these forms:

- `{"kind":"copy","dst":"x","src":"y"}`
- `{"kind":"const","dst":"x","value":1}` (integer value)
- `{"kind":"binary","dst":"z","op":"add","left":"x","right":"y"}` (`op` is `add`, `sub`, or `mul`)

Output has `universe` (expressions from all blocks), `blocks` (reachable blocks with `id`, `in`, and `out` arrays), and `repeated` (objects with `block`, zero-based `index`, and `expr`). Expressions are objects with `op`, `left`, and `right`. Blocks are sorted by ID, expressions lexicographically by operation name, left operand, then right operand, and occurrences by block ID and instruction index. Unreachable blocks contribute to the universe but not to the dataflow results.

For `example.json`, the output is:

```json
{"universe":[{"op":"add","left":"x","right":"y"}],"blocks":[{"id":"entry","in":[],"out":[{"op":"add","left":"x","right":"y"}]},{"id":"join","in":[],"out":[{"op":"add","left":"x","right":"y"}]},{"id":"left","in":[{"op":"add","left":"x","right":"y"}],"out":[{"op":"add","left":"x","right":"y"}]},{"id":"right","in":[{"op":"add","left":"x","right":"y"}],"out":[]}],"repeated":[{"block":"join","index":1,"expr":{"op":"add","left":"x","right":"y"}}]}
```
