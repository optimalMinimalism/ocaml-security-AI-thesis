# Analisi di liveness

Richiede OCaml 5.x, dune 3.x e yojson. Per esempio, con opam:

```sh
opam install dune yojson
```

Compilazione ed esecuzione:

```sh
dune build
dune exec ./main.exe -- example.json
```

Il risultato atteso per `example.json` è in `example-output.json`. L'output contiene un elenco di blocchi e un elenco globale di istruzioni, entrambi ordinati per identificatore; gli insiemi sono array ordinati. L'analisi include anche i blocchi non raggiungibili dall'ingresso.
