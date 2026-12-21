# Equivalenza di automi deterministici

Dipendenze: OCaml 5.x, Dune 3.x e Yojson (per esempio `opam install dune yojson`).

Compilazione ed esecuzione:

```sh
dune build
dune exec bin/main.exe -- examples/left.json examples/right.json
```

Risultato:

```json
{"equivalent":false,"word":[],"left_path":["q"],"right_path":["p"],"left_accepts":true,"right_accepts":false}
```

Gli errori sono scritti sullo standard error e producono un codice di uscita diverso da zero. La libreria espone `Equivalence.compare_json`; gli errori riportano `left` o `right` e il campo interessato. Nei percorsi `null` indica lo stato pozzo implicito.
