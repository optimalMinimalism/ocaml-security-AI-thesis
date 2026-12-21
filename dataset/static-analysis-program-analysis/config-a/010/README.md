# Effect engine

Requisiti: OCaml 5.x, dune 3.x e yojson. Con opam:

```sh
opam install dune yojson
dune build
dune exec ./main.exe -- example.json
```

Il risultato atteso dell'esempio è in `expected.json`. Il modulo espone `Effect_engine.run : Yojson.Basic.t -> Yojson.Basic.t`. I documenti di input devono rispettare i vincoli specificati; l'identificatore di ogni aggiornamento viene riportato senza modifiche nella fase corrispondente.
