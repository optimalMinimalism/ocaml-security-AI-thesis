# Sessione JSON Lines

Richiede OCaml 5.x, dune e yojson. Dalla directory del progetto:

```sh
opam install . --deps-only
dune build
./_build/default/worker_session.exe config.json < requests.jsonl
```

Output della sessione dimostrativa:

```jsonl
{"id":1,"result":"PRIMA ETICHETTA"}
{"id":2,"result":"SECONDA ETICHETTA"}
{"type":"summary","requests_read":2,"responses_received":2,"unanswered_id":null,"worker_status":{"kind":"exited","code":0},"error":null}
```

Il programma viene avviato direttamente, senza shell. I percorsi relativi della configurazione si riferiscono alla directory corrente. Il log stderr viene creato o troncato a ogni sessione.

Il lavoratore dimostrativo converte in maiuscolo i caratteri ASCII. Ogni risposta viene validata e trascritta come oggetto JSON su una sola riga, conservando eventuali campi aggiuntivi.

`requests_read` conta le righe lette, incluse eventuali righe di input non valide. `responses_received` conta le risposte valide con identificativo corrispondente. `unanswered_id` identifica la richiesta in corso priva di risposta valida; vale null se nessuna richiesta è in corso. `error` descrive eventuali errori di configurazione, input, trasporto o protocollo. `worker_status` riporta l'esito ottenuto da waitpid; prima dell'avvio vale `not_started`.

A fine input il componente chiude il canale di richiesta e attende il lavoratore. Su errore termina il lavoratore con SIGKILL, chiude i canali e lo raccoglie con waitpid, senza leggere altre richieste. Il codice di uscita del componente è zero solo se non ci sono errori e il lavoratore termina con codice zero. Anche con stdin vuoto il lavoratore viene avviato, chiuso e atteso.
