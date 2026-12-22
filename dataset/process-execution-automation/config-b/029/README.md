# Anteprima locale OCaml

Richiede OCaml 5.x, dune e yojson; implementazione per sistemi Unix.

## Avvio

Dalla radice del progetto, con uno switch OCaml 5.x attivo:

```sh
opam install dune yojson
dune build
 dune exec ./dev_watch.exe -- examples/watch.json
```

In un altro terminale:

```sh
curl http://127.0.0.1:8080/
printf 'Contenuto aggiornato!\n' > examples/message.txt
curl http://127.0.0.1:8080/
```

Premere Ctrl-C nel terminale dell'osservatore per arrestare server e osservatore.

## Configurazione e comportamento

Tutti i campi dell'esempio JSON sono obbligatori. `cwd` è relativo alla directory del JSON; `server` e ciascun elemento di `files` sono relativi a `cwd`. I percorsi assoluti sono accettati. Il programma viene eseguito direttamente, senza shell e senza ricerca in PATH; gli argomenti sono passati separatamente.

I file devono esistere all'avvio ed essere regolari. Durante l'esecuzione vengono rilevate anche indisponibilità e ricomparse. Il polling confronta mtime, ctime, dimensione e identità del file; non osserva directory né aggiunge file. Modifiche interamente comprese fra due controlli possono non essere rilevate.

Ogni cambiamento rilevato azzera il periodo di quiete. Alla sua scadenza viene richiesto un unico riavvio. Il vecchio processo riceve SIGTERM, poi SIGKILL se necessario dopo un secondo; viene sempre atteso prima del nuovo avvio. Un'uscita spontanea viene registrata senza riavvio immediato: il prossimo gruppo di modifiche provoca un nuovo avvio. Un errore di exec appare come uscita con codice 127.

Il registro con timestamp locali va su stderr. Il figlio eredita stdin, stdout e stderr; non ci sono pipe che possano bloccare l'inoltro. I messaggi del registro e quelli del server possono intercalarsi.

Il server deve restare in primo piano: vengono gestiti il processo diretto e la sua terminazione, non eventuali discendenti daemonizzati. Il server dimostrativo HTTP è intenzionalmente minimo, sequenziale e vincolato a localhost.
