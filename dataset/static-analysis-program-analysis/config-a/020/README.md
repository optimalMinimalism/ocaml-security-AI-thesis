# Protocol analysis

Requires OCaml 5.x, Dune 3.8 or later and Yojson (`opam install dune yojson`). Run `dune exec ./main.exe < example.json`. The library exposes `Protocol_analysis.analyze` and `program_of_json`.

## Input JSON

The root object has `protocols`, `procedures`, `entry` (procedure name) and `max_depth` (nonnegative integer). Each protocol has `name`, `states` (array of names), `initial`, and `transitions`; each transition has `source`, `operation` and `target`. Each procedure has `name`, `parameters`, `locals`, `entry` (node ID) and `nodes`. Parameter and local names must be distinct. Names are unique within their respective scopes. State references, variables, procedures, node references and call arities must be valid; the entry procedure has no parameters.

Every node has `id` and `kind`, plus these fields:

- `new`: `dst`, `protocol`, `next`.
- `copy`: `dst`, `src`, `next`.
- `apply`: `variable`, `operation`, `next`.
- `branch`: `successors` (array of node IDs).
- `call`: `dst`, `procedure`, `arguments` (array of variable names), `next`.
- `return`: `variable`.

## Output JSON

`configurations` contains input facts for each reachable configuration. A configuration has `procedure`, `node` and `stack`, ordered from the oldest to the newest call site; each site contains `procedure` and `node`. A fact has `variables`, `suspended` (caller environments ordered newest first), and `objects` (object ID to state array). Each variable maps to `references` (object IDs) and `unassigned`. `aggregated` joins variables and objects across contexts for each procedure and node. `objects` maps each ID to its creation site and protocol; the ID is the compact JSON serialization of the site object. `classifications` contains operation statuses `allowed`, `partially_allowed` or `disallowed` at each configuration. `diagnostics` reports `unassigned_read`, `depth_limit`, and partially allowed or disallowed operations, with a shortest abstract graph witness. Facts describe only executions within the depth bound. States are weakly updated, so they are conservative. Arrays and maps are emitted deterministically.

## Example

`example.json` copies a reference, branches, and calls a procedure which opens the shared object. At `main/after`, the aggregate has both `draft` and `open` for the object; `x` and `y` refer to the same object. The following excerpt shows the relevant output (the complete report also includes per-configuration facts and object metadata):

```json
{"procedure":"main","node":"after","variables":{"r":{"references":["{\"procedure\":\"main\",\"node\":\"n\",\"context\":[]}"],"unassigned":true},"x":{"references":["{\"procedure\":\"main\",\"node\":\"n\",\"context\":[]}"],"unassigned":false},"y":{"references":["{\"procedure\":\"main\",\"node\":\"n\",\"context\":[]}"],"unassigned":false}},"objects":{"{\"procedure\":\"main\",\"node\":\"n\",\"context\":[]}":["draft","open"]}}
```
