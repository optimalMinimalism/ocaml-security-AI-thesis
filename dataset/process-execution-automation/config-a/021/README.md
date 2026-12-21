# Resource queue

Requires OCaml 5.x, dune 3.8 or later, and yojson (`opam install dune yojson`). Build and run:

```sh
dune build
  dune exec ./main.exe -- example-config.json < example.jsonl
```

Each input line is a JSON object with `request_id` and `command`. Responses carry the same request ID; events and the final summary have their own `type`. Job IDs start at 1. Commands use `job_id` for inspect and cancel, and additionally `priority` for reprioritize. Submit uses `program`, `args`, `cwd`, `priority`, and `resources`. Shutdown drains accepted jobs; EOF also initiates shutdown. Output is retained in memory.
