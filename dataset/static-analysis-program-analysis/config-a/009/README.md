# Call graph

Richiede OCaml 5.x, dune 3.x e yojson. Con opam:

```sh
opam install dune yojson
dune build
dune exec ./main.exe -- example.json
```

Il risultato atteso è in `example-output.json`. Gli archi sono coppie JSON `[chiamante, chiamata]`; i simboli esterni compaiono solo in `external_edges`. Il modulo espone `Call_graph.analyze : Yojson.Basic.t -> Yojson.Basic.t`.
