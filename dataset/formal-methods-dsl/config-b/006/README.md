# Temporal

Richiede OCaml 5.x e Dune 3.x. Non sono necessarie librerie esterne: il codice usa soltanto la libreria standard OCaml.

Eseguire dalla directory del progetto:

```sh
dune exec ./main.exe
```

L'esempio valuta `(G (F ready))` sulla traccia `[["ready"]; []; ["ready"]]`. Output atteso:

```text
Formula: (G (F ready))
Valori: [true; true; true]
Valore iniziale: true
```
