# worker_session

Richiede OCaml 5.x, dune >= 3.0 e yojson; unix è incluso in OCaml.

```sh
opam install 'ocaml>=5.0.0' 'dune>=3.0' yojson
dune build
printf '%s\n' '"ciao"' '"etichetta"' | _build/default/worker_session.exe config.json
```

Output:

```jsonl
{"id":1,"result":"CIAO"}
{"id":2,"result":"ETICHETTA"}
{"type":"summary","requests_read":2,"responses_received":2,"unanswered_id":null,"worker_status":{"kind":"exited","code":0},"error":null}
```

Il worker dimostrativo mantiene una cache in memoria e converte le lettere ASCII in maiuscolo. Il suo stderr viene scritto in `worker.stderr.log`, troncato all'avvio. Programma e argomenti sono passati direttamente senza shell; i percorsi relativi sono risolti rispetto alla directory corrente.

`requests_read` conta le righe lette dallo stdin, inclusa un'eventuale riga non valida. `responses_received` conta soltanto le risposte valide e corrispondenti. `unanswered_id` identifica la richiesta inviata o tentata senza risposta valida. `worker_status` descrive l'esito restituito da waitpid; è null se il processo non è stato avviato. I numeri di segnale sono quelli esposti da OCaml Unix.

In caso di errore di protocollo o I/O la sessione termina forzatamente il worker con SIGKILL, chiude le pipe e attende il processo. Se il worker chiude stdout senza rispondere, non vengono lette altre richieste: il componente chiude il suo stdin e ne attende la conclusione. Non sono previsti timeout. Dopo l'ultimo input, stdout del worker viene drenato prima di attenderlo; eventuali righe ulteriori sono segnalate come output non richiesto.

Un input vuoto avvia comunque il worker e produce il riepilogo con conteggi zero:

```sh
_build/default/worker_session.exe config.json < /dev/null
```

Codici di uscita: 0 per sessione riuscita e worker terminato con codice 0; 1 per errori o esito non riuscito del worker; 2 per argomenti CLI errati.
