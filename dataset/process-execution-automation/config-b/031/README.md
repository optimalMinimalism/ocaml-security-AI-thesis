# Resource queue

Richiede OCaml 5.x, dune e yojson; `unix` è incluso con OCaml.

```sh
opam install . --deps-only
dune build
sh example/demo.sh
```

Avvio interattivo:

```sh
dune exec ./main.exe -- example/config.json
```

Inviare un oggetto JSON per riga. I campi comuni sono `request_id` e `command`; gli identificatori dei lavori sono interi incrementali a partire da 1. `request_id` può essere qualsiasi valore JSON. Errori di parsing senza identificatore recuperabile restituiscono `request_id: null`.

Comandi:

- `submit`: `program`, `args` (senza argv[0]), `cwd`, `priority`, `resources`.
- `reprioritize`: `job_id`, `priority`.
- `cancel`, `inspect`: `job_id`.
- `pause`, `resume`, `list`, `shutdown`: nessun altro campo richiesto.

`program` viene risolto con execvp, senza shell implicita. `cwd` relativo è risolto rispetto alla directory del servizio. Stdin dei figli è `/dev/null`. Solo i processi diretti sono annullati, non eventuali discendenti.

Stdout del servizio contiene esclusivamente JSON Lines: `type` è `response`, `event` oppure `summary`. Gli eventi descrivono ogni transizione, inclusa la creazione in attesa. Le risposte precedono la successiva decisione di scheduling; gli eventi causati direttamente dal comando possono precederne la risposta. Il riepilogo è l'ultima riga.

`inspect`, `list`, eventi e riepilogo includono output separati e risultato. `stdout` e `stderr` sono stringhe esadecimali (`output_encoding: "hex"`), così anche output binario o UTF-8 non valido resta JSON valido. Per esempio `66697273740a` rappresenta `first\n`. Gli output sono snapshot e restano integralmente in memoria per tutta la sessione: usare processi fidati e output limitato.

Le risorse vengono prenotate tutte insieme e rilasciate solo dopo waitpid, anche durante l'annullamento. SIGTERM è seguito da SIGKILL dopo circa un secondo, se necessario. I timer e il polling hanno granularità nominale di 50 ms; le scritture JSON possono subire backpressure dal lettore di stdout. Il lettore deve quindi consumare continuamente stdout.

Alla raccolta del processo diretto vengono drenati i byte disponibili e chiuse le sue pipe: non si attende che eventuali discendenti chiudano descrittori ereditati. Un errore di exec/chdir è distinto nel risultato come `spawn_error`.

Shutdown revoca la pausa e drena i lavori accettati; durante questo intervallo accetta solo `inspect` e `list`. EOF equivale a shutdown. Un servizio già vuoto può terminare immediatamente dopo la risposta a shutdown, senza aspettare altri comandi.

L'esempio mette inizialmente in pausa, inserisce tre lavori su due risorse, cambia una priorità, riprende, annulla il primo lavoro e richiede shutdown mentre la coda è nuovamente in pausa. Non richiede dispositivi speciali.
