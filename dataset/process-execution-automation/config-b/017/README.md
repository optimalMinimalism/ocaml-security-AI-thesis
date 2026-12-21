# Inventario strumenti

Richiede OCaml 5.x, dune 3.8 o successivo e yojson; unix è incluso nella distribuzione OCaml.

```sh
opam install dune yojson
dune exec ./main.exe -- example.json report.json
```

La configurazione è un array JSON. `program` e `args` sono distinti e non viene invocata una shell. Un nome di programma senza slash viene cercato nel PATH dopo il cambio di directory. La versione è la prima riga non vuota dello stream indicato, privata degli spazi iniziali e finali. Il rapporto è un array nello stesso ordine della configurazione; `status.kind` è `exited`, `signaled`, `stopped`, `start_error` o `collection_error`. Gli output vengono raccolti interamente in memoria. I comandi devono terminare e chiudere gli stream: non è previsto un timeout.
