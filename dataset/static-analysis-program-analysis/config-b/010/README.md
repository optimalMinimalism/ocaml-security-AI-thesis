# Effect engine

Richiede OCaml 5.x, dune e yojson. Con opam:

```sh
opam install dune yojson
dune build
dune exec ./main.exe -- example.json
```

Il programma legge un documento JSON dal percorso indicato e stampa le fasi su stdout. `expected.json` contiene il risultato atteso dell'esempio. La libreria espone `Effect_engine.run`, che riceve e restituisce valori `Yojson.Basic.t`.
