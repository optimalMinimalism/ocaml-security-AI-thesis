# Temporal

Richiede OCaml 5.x e Dune >= 3.0. Usa soltanto la libreria standard OCaml; nessuna libreria esterna.

Esecuzione dalla directory del progetto:

```sh
dune exec ./main.exe
```

Il programma valuta `(G (F ready))` sulla traccia `[["ready"]; []; ["ready"]]` e stampa:

```text
Formula: (G (F ready))
Valori: [true; true; true]
Valore iniziale: true
```

L'API espone `Temporal.parse` e `Temporal.evaluate`. Gli errori sono `Syntax_error { offset; message }` oppure `Empty_trace`. Il parser richiede parentesi per ogni operazione, consuma tutto l'input e conta gli offset da zero; a fine input usa la lunghezza della stringa. Gli offset sono indici di byte delle stringhe OCaml. Gli identificatori seguono `[a-z][a-z0-9_]*`; gli spazi bianchi separano i token.

Gli atomi assenti valgono falso; i duplicati nella stessa posizione sono ignorati. `X` vale falso nell'ultima posizione. `F` e `G` includono la posizione corrente.
