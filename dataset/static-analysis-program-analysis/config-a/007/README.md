# Loops

Richiede OCaml 5.x, dune e yojson. Con opam:

```sh
opam install dune yojson
dune build
dune exec ./main.exe -- example.json
```

Il risultato atteso è in `expected.json`. Le mappe JSON dei dominatori sono indicizzate per identificatore del blocco; gli archi di ritorno usano i campi `source` e `target` e sono ordinati per sorgente, poi destinazione. Le relazioni di contenimento sono ordinate per intestazione interna, poi esterna.
