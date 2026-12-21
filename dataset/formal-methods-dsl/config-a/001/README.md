# Analizzatore temporale

Requisiti: OCaml 5.x e Dune 3.x. L'unica libreria utilizzata è la libreria standard di OCaml; non servono dipendenze aggiuntive.

Dalla directory del progetto:

```sh
dune exec ./main.exe
```

L'eseguibile valuta `(G (F ready))` sulla traccia `[["ready"]; []; ["ready"]]` e stampa:

```text
Formula: (G (F ready))
Valori: [true; true; true]
Valore iniziale: true
```

Uso del modulo:

```ocaml
let result =
  match Temporal.parse "(G (F ready))" with
  | Error error -> Error error
  | Ok formula ->
      Temporal.evaluate formula [["ready"]; []; ["ready"]]
```

Il parser richiede le parentesi per ogni operazione, consuma tutto l'input e ignora gli spazi tra i token. Gli identificatori rispettano `[a-z][a-z0-9_]*`; `true` e `false` sono costanti riservate. Le parentesi aggiuntive intorno a una sola formula, come `(ready)`, non appartengono alla grammatica.

Gli errori sintattici contengono un offset a partire da zero e un messaggio. Alla fine dell'input l'offset coincide con `String.length` dell'input. La traccia vuota restituisce `Empty_trace`. Gli atomi ripetuti in una posizione sono eliminati mediante un insieme; quelli assenti valgono falso. `X` vale falso nell'ultima posizione, mentre `F` e `G` includono la posizione corrente.
