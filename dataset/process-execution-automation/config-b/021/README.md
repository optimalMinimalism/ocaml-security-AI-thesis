# Resource queue

Richiede OCaml 5.x, dune >= 3.8 e yojson (`opam install dune yojson`). Compilare ed eseguire:

```sh
dune build
cat example/commands.jsonl | dune exec ./main.exe -- example/config.json
```

La configurazione contiene `resources` e `max_processes`. Ogni riga di input è un oggetto JSON con `request_id` non nullo e `command`. Le risposte hanno `type: response`, gli eventi di transizione `type: event`; il riepilogo finale ha `type: summary`. Gli identificatori dei lavori sono interi assegnati progressivamente da 1. Le priorità maggiori sono preferite. Le interrogazioni `inspect` e `list` restituiscono anche output e risultato parziali o finali. I byte di output vengono conservati in memoria. Dopo `shutdown` sono accettati solo `inspect` e `list`, fino al completamento; EOF avvia anch'esso la chiusura. La terminazione attende anche la chiusura degli stream ereditati dai processi figli.

L'avvio usa fork ed exec: un errore di chdir o exec è riportato nello stderr del lavoro e come uscita non zero. L'annullamento segnala il processo direttamente, non l'intero gruppo di processi. Un comando `shutdown` può terminare immediatamente il servizio se non restano lavori o stream aperti.
