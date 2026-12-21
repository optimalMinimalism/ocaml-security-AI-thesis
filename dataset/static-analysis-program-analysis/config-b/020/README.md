# Protocol analysis

Requires OCaml 5.x, Dune >= 3.8, and Yojson (`opam install dune yojson`). Run `dune exec ./main.exe < example.json`. The executable reads one JSON value from standard input and writes a JSON report. Invalid input terminates with a nonzero exit status and an error on stderr. The library exposes `Protocol_analysis.program_of_json` and `Protocol_analysis.analyze`.

## Input schema

All fields listed below are required. Identifiers, variable names, operation names, and states are strings; lists are JSON arrays.

* The program is `{ "protocols": [protocol], "procedures": [procedure], "entry": procedure_name, "max_depth": nonnegative_integer }`.
* A protocol is `{ "name": name, "states": [state], "initial": state, "transitions": [{"source": state, "operation": name, "target": state}] }`. Multiple transitions for the same source and operation represent nondeterministic destinations. States and transition endpoints must be declared in that protocol.
* A procedure is `{ "name": name, "params": [variable], "locals": [variable], "entry": node_id, "nodes": [node] }`. Procedure and protocol names must be unique; node IDs must be unique within a procedure. Parameters and locals must be distinct and contain no duplicates. The entry procedure has no parameters. Every variable used by a node must be declared in its procedure.
* Nodes have an `id` and `kind`, plus the following fields:
  * `{"id": id, "kind": "new", "dst": variable, "protocol": name, "next": id}`
  * `{"id": id, "kind": "copy", "dst": variable, "src": variable, "next": id}`
  * `{"id": id, "kind": "apply", "variable": variable, "operation": name, "next": id}`
  * `{"id": id, "kind": "branch", "successors": [id]}`
  * `{"id": id, "kind": "call", "dst": variable, "procedure": name, "arguments": [variable], "next": id}`
  * `{"id": id, "kind": "return", "variable": variable}`

All referenced nodes, procedures, and protocols must exist; calls must have the declared arity. These are input preconditions, not a complete validation contract.

## Report schema and semantics

`configurations` contains one item per reachable configuration: `configuration` is `{procedure,node,stack}`, where `stack` is an outermost-first array of `{procedure,node}` call sites. `variables` maps each local and parameter to `{references:[object_id],unassigned:boolean}`. `saved` lists suspended caller environments in the same order as the stack. `objects` maps object IDs to `{protocol,states}`. An object ID is the compact JSON serialization of its creation configuration, encoded as a JSON string; this makes it unambiguous even with unusual names. Object maps include objects reachable in the abstract execution, including those no longer referenced by a current variable.

`aggregated` joins variables and objects across contexts for each reachable `{procedure,node}`; suspended caller environments are intentionally not aggregated. `operations` gives each reachable apply with at least one object/state pair its `configuration`, `variable`, `operation`, and `classification` (`allowed`, `partially_allowed`, or `disallowed`). `diagnostics` contains `kind`, `configuration`, and `witness`, plus `variable` for read and operation diagnostics. Kinds are `unassigned_read`, `operation_disallowed`, `operation_partially_allowed`, and `depth_limit`. Witnesses are paths in the discovered abstract configuration graph, not proofs of concrete feasibility. Calls beyond the limit have no successor; returns from the entry have none. Results describe only paths within the bound. Arrays and maps are produced deterministically.

Updates to object states are weak: prior states remain, and all applicable destinations are added. Allocations at the same site and context share one abstract object, so repeated allocation adds the initial state. Variables are assigned strongly; joins union alternatives. Thus, for example, changing `draft` to `open` leaves both states possible. Classification counts transitions over all possible object/state pairs, independently of unassigned-read diagnostics.

## Example

`example.json` includes a reference copy, a branch, and a call that modifies the passed object. `example-output.json` is the complete output. On the branch through `edit`, the later operation is partially allowed because weak update retains `draft` alongside `open`. The other branch reaches the return without the call; their facts join there.
