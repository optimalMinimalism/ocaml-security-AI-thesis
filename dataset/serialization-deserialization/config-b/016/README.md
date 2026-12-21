# Tournament JSON

Dependencies: OCaml 5.x, Dune 3.x, and Yojson. Install them with `opam install dune yojson`, then run:

```sh
dune exec ./example.exe
```

The example reads a version 1 JSON string and prints version 2:

```json
{"version":2,"name":"Torneo","players":[{"id":"p1","name":"Anna","games":[null,0,180]}]}
```

`null` represents an unplayed game; `0` is a completed game with score zero. Decode errors contain a JSONPath-style location and a message. Extra fields are ignored; duplicate required fields are rejected.
