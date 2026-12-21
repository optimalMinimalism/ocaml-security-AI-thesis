# Orchestratore MirageOS

Implementazione per OCaml 5.x e MirageOS 4.x. Tutto lo stato vive in memoria: lavori terminali, contatori ed esiti restano consultabili fino all'arresto del processo. Nessuna persistenza dopo un riavvio. Gli identificativi iniziano da 1; gli indici dei passi da 0.

## Dipendenze e build Unix

Servono opam, un compilatore C, pkg-config e le dipendenze di sistema richieste da opam. In una directory contenente questi file:

```sh
opam switch create . 5.2.1
 eval $(opam env)
opam install mirage dune lwt cohttp-mirage mirage-stack mirage-time cstruct ipaddr uri yojson
mirage configure -t unix
make depend
make
```

Mirage genera, fra gli altri, `main.ml`, `key_gen.ml`, `dune.build`, i metadati opam e il Makefile. Non modificarli manualmente. Il file `dune` include le regole generate. Mirage può rigenerare anche i file di supporto Dune durante la configurazione.

Il server usa il dispositivo HTTP Mirage, collegato mediante conduit allo stesso stack utilizzato dal client TCP. Il client di consegna invia POST HTTP/1.0 con Content-Length e Connection: close; accetta risposte HTTP/1.0 o HTTP/1.1 prive di Transfer-Encoding, gestisce risposte informative, Content-Length e corpi delimitati dalla chiusura. Un server conforme non deve inviare Transfer-Encoding in risposta a una richiesta HTTP/1.0. Errori di connessione, lettura, scrittura, framing o troncamento diventano esiti di trasporto. Le risposte vengono consumate senza accumularne il corpo. La dimensione massima delle intestazioni di risposta è 64 KiB.

I ritardi usano `Mirage_time.S.sleep_ns`. Non è applicato un timeout aggiuntivo: come richiesto, il laboratorio deve terminare ogni richiesta con risposta o errore di trasporto.

## Avvio ed esempio

Su Unix lo stack socket permette di raggiungere il laboratorio tramite 127.0.0.1. In tre terminali, dopo avere attivato lo switch opam:

```sh
python3 example/lab.py
```

```sh
./lab_orchestrator --api-port=8080 --concurrency=1
```

```sh
python3 example/demo.py
```

La porta API e K sono parametri runtime; valori non validi impediscono l'avvio. Il laboratorio conta separatamente i tentativi per percorso: riavviarlo prima di ripetere l'esempio. L'esempio interroga gli stati per sincronizzarsi, invece di assumere una durata fissa dell'esecuzione.

## API

- `POST /jobs`: oggetto con il solo campo `steps`, lista non vuota. Ogni passo richiede esattamente `url`, `body`, `max_attempts`, `retry_delay_ms`. Restituisce 202 con rappresentazione iniziale queued.
- `GET /jobs/<id>`: rappresentazione completa del lavoro, 200.
- `DELETE /jobs/<id>`: rappresentazione dopo la richiesta di annullamento, 200. Durante HTTP lo stato resta running con `cancel_requested=true`; l'esito finale sarà cancelled.
- `POST /control`: oggetto `{"paused":true}` oppure `{"paused":false}`. Restituisce il riepilogo, 200.
- `GET /summary`: pausa, limite, slot occupati e conteggi di tutti gli stati, 200.

Identificativi sconosciuti restituiscono 404. JSON e operazioni non validi restituiscono 400. Campi aggiuntivi o duplicati sono rifiutati. Le risposte contengono `Content-Type: application/json`.

Ogni passo espone `attempts` e `last_outcome`: null prima del primo esito, poi `{"http_status":503}` oppure `{"transport_error":"..."}`. `current_step` resta null per lavori mai avviati e conserva l'ultimo indice eseguito dopo la conclusione. I tentativi aumentano immediatamente prima dell'invio; durante una richiesta in corso l'ultimo esito conserva quello del tentativo precedente.

La coda è FIFO. Lo slot resta occupato durante i ritardi. La pausa riguarda soltanto nuovi avvii. L'annullamento di queued e waiting_retry è immediato; quello di running viene applicato dopo aver registrato l'esito della richiesta in corso, anche se quest'ultima conclude con successo l'ultimo passo. Annullare un lavoro terminale non lo modifica.
