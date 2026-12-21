# Esempio Temporal

Dipendenze: OCaml 5.x, Dune 3.x e la libreria standard di OCaml. Non sono necessarie librerie esterne.

Eseguire:

```sh
dune exec ./main.exe
```

L'esempio valuta `(G (F ready))` sulla traccia `[["ready"]; []; ["ready"]]` e stampa:

```text
Valori: [true; true; true]
Valore iniziale: true
```
