# Loops

Richiede OCaml 5.x, Dune e Yojson. Con opam:

```sh
opam install dune yojson
dune build
dune exec ./main.exe -- example.json
```

Il risultato atteso dell'esempio è in `expected.json`. Il modulo espone `Loops.analyze : Yojson.Basic.t -> Yojson.Basic.t`. I dominatori e i dominatori immediati sono oggetti indicizzati per identificatore; gli archi di ritorno sono oggetti con `source` e `target`. Gli archi sono ordinati per sorgente e poi destinazione, le relazioni di contenimento per `inner` e poi `outer`.
