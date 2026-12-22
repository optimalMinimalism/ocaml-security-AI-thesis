# Translation_package

Richiede OCaml 5.x, Dune >= 3.0 e Yojson (modulo Yojson.Basic).

```sh
opam install 'ocaml>=5.0' 'dune>=3.0' yojson
dune exec ./main.exe
```

L'esempio carica due lingue, risolve un riferimento e un plurale tramite fallback, poi tenta una finalizzazione con riferimento inesistente. Il pacchetto precedente risponde sia durante il caricamento sia dopo l'errore. Infine viene esportato.

Gli errori espongono fase, messaggio, lingua e chiave opzionali. Per gli errori sul testo risolto, lingua e chiave identificano il messaggio terminale. Le chiavi ordinarie mancanti sono ammesse; tutti i riferimenti dichiarati vengono invece verificati alla finalizzazione. I campi JSON sconosciuti e duplicati sono rifiutati.

L'esportazione non espande i riferimenti e ordina lingue e chiavi tramite il confronto lessicografico OCaml delle stringhe. Include anche i cataloghi vuoti.

Le operazioni usano snapshot immutabili dei pacchetti; il caricamento non modifica quello attivo. Le chiamate sullo stesso oggetto devono essere serializzate dal chiamante se usato da più domini OCaml. Non è richiesta alcuna sospensione delle risoluzioni tra una chiamata di caricamento e la successiva.
