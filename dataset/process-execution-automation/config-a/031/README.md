# Resource queue

Servizio locale per OCaml 5.x, Unix e Yojson. Non usa thread: un ciclo con `select`, pipe non bloccanti e `waitpid WNOHANG` gestisce input e processi. Ogni processo riceve EOF su stdin tramite `/dev/null`. Programma e argomenti passano direttamente a `execvp`; per usare una shell occorre richiederla esplicitamente.

## Installazione ed esempio

```sh
opam install 'ocaml>=5.0' 'dune>=3.8' 'yojson>=2.0'
dune build
bash example/run.sh
```

L'esempio mette in pausa la coda, accetta tre lavori, aumenta la priorità del secondo, annulla il terzo e riprende. Il secondo viene avviato prima del primo; possono poi funzionare contemporaneamente perché richiedono risorse diverse. Una seconda pausa lascia proseguire i processi attivi. `shutdown` rimuove la pausa e attende tutti i lavori accettati. L'esempio interroga un lavoro durante la chiusura e mostra il rifiuto di un comando non consentito.

Uso interattivo:

```sh
dune exec ./main.exe -- example/config.json
```

Inviare un oggetto JSON per riga. `request_id` deve essere una stringa o un intero. I comandi sono:

- `submit`: `program`, `args` (array di stringhe), `cwd`, `priority` (intero), `resources` (oggetto nome/quantità).
- `reprioritize`: `job_id`, `priority`.
- `cancel`, `inspect`: `job_id`.
- `pause`, `resume`, `list`, `shutdown`: nessun altro campo necessario.

Gli identificatori dei lavori sono interi crescenti a partire da 1. Le risorse devono essere note, con quantità comprese fra zero e capacità totale. È valido anche `{}`. Le capacità e `max_processes` devono essere interi positivi. I numeri devono rientrare nel tipo `int` OCaml. Sono rifiutati i campi JSON duplicati; i campi aggiuntivi sono ignorati.

Ogni risposta ha `type: "response"`, `request_id`, `ok` e `data` oppure `error`. Un input JSON non valido produce una risposta con identificatore nullo quando non è recuperabile. Gli eventi hanno `type: "event"`, `event: "state_changed"`, `job_id`, `from`, `to` e uno snapshot `job`. L'accettazione produce una transizione da `null` a `waiting`. Un evento può precedere la risposta del comando che lo ha causato.

Gli stati sono `waiting`, `running`, `cancelling`, `completed`, `failed`, `cancelled`. La prenotazione avviene prima del fork; un errore di fork, cambio directory o exec produce `failed` con risultato `start_error`. L'errore di exec è distinto da un programma che termina autonomamente con codice 127. Lo stato `running` indica che il processo è stato creato: può essere seguito da `failed` se l'avvio nel figlio fallisce.

Una decisione di scheduling scorre i lavori per priorità decrescente e identificatore crescente, saltando quelli temporaneamente incompatibili. Non avviene preemption. Le risorse vengono liberate solo alla raccolta di `waitpid`, anche durante l'annullamento. Un lavoro in annullamento riceve SIGTERM e, dopo circa un secondo, SIGKILL se ancora vivo. Il controllo avviene ogni 50 ms circa, salvo ritardi del sistema o del consumatore di stdout. Il risultato dello stato rimane `cancelled`, mentre `result` conserva l'esito effettivo del processo. SIGTERM e SIGKILL sono indirizzati al processo del lavoro, non ai suoi eventuali discendenti.

`inspect` e `list` includono risorse richieste e assegnate, output e risultato. `stdout_base64` e `stderr_base64` rappresentano separatamente tutti i byte raccolti fino allo snapshot; `output_encoding` vale `base64`. Per esempio:

```sh
printf '%s' 'cmVuZGVyLWRvbmUK' | base64 --decode
```

La terminazione dello stato viene annunciata dopo la raccolta del processo e l'EOF di entrambe le pipe, così gli snapshot terminali e il riepilogo contengono l'output completo. Il servizio non cattura soltanto testo UTF-8: base64 preserva anche dati binari. Tutti i risultati e gli output restano in memoria per la sessione, senza limiti artificiali; dimensionare la memoria per il carico previsto. Anche le richieste stdin vengono conservate fino al completamento della riga.

`shutdown`, oppure EOF su stdin, impedisce nuove accettazioni e rimuove la pausa. Durante la chiusura restano ammessi solo `inspect` e `list`; anche un ulteriore `shutdown` riceve un errore di chiusura in corso. L'ultimo oggetto ha `type: "summary"`, conteggi per stato e snapshot completi dei lavori. Il servizio termina appena tutti i lavori sono terminali e le righe già accodate internamente sono state elaborate.

I lavori devono chiudere i propri stream alla fine; un discendente che eredita le pipe può ritardarne l'EOF. Un lavoro che non termina può trattenere la chiusura ordinata: prima di `shutdown` è possibile annullarlo. Il processo principale richiede un consumatore che legga stdout; come per gli altri programmi a pipe, la contropressione sull'output può sospendere il servizio. Errori nella configurazione vengono scritti su stderr e causano uscita 2.
