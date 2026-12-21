# workflow_runner

Implementazione per OCaml 5.x su sistemi Unix/POSIX. Dipendenze: dune >= 3.11, yojson >= 2.0 e unix, distribuita con OCaml.

## Compilazione e uso

Dalla radice del progetto:

```sh
opam install . --deps-only
 dune build
 dune exec workflow_runner -- examples/plan.json example-run
 dune exec workflow_runner -- examples/plan.json example-run --resume
```

La prima esecuzione richiede una RUN_DIR vuota o inesistente. La ripresa richiede lo snapshot precedente e lo stesso piano. Riprendere un'esecuzione già conclusa restituisce il rapporto conservato senza avviare programmi.

Il piano dimostrativo crea una risorsa comune, esegue due rami concorrenti e infine compone `examples/publication.txt`. `branch_a` fallisce con codice 7 al primo tentativo e riesce al secondo grazie a un marcatore persistente.

Per osservare una ripresa dopo interruzione, usare una nuova directory di esecuzione e premere Ctrl-C durante il lavoro, quindi invocare lo stesso comando con `--resume`. Il runner termina e attende i processi attivi prima di uscire; nello snapshot tali tentativi restano `running` e vengono classificati `interrupted` alla ripresa. Per un arresto forzato esterno, assicurarsi che i precedenti programmi non siano più attivi, come previsto dal contratto.

Per ripetere da zero la dimostrazione, scegliere una nuova RUN_DIR e rimuovere prima `examples/first-attempt.marker`, `examples/seed.txt`, `examples/a.txt`, `examples/b.txt` e `examples/publication.txt`.

## Semantica

- `cwd` relativo è risolto rispetto alla directory del piano. Un `program` con slash relativo è risolto nella directory del lavoro; senza slash viene cercato tramite PATH. Gli argomenti sono passati direttamente, senza shell. stdin è `/dev/null`.
- Gli identificativi devono essere univoci e non vuoti. Limiti, dipendenze e cicli vengono verificati prima dell'avvio di qualsiasi processo.
- I posti liberi sono assegnati scandendo i lavori nell'ordine del piano. `retry_wait` non occupa posti. Una dipendenza fallita blocca transitivamente i dipendenti, non i rami indipendenti.
- Un tentativo viene consumato prima della preparazione dell'avvio. Anche errori di apertura dei log, fork, cambio directory ed exec consumano il tentativo. I risultati distinguono `exit`, `signal`, `timeout`, `start_error` e `interrupted`; per `exit` è presente `exit_code`.
- Il timeout decorre dall'inizio del tentativo. Il controllo avviene con polling fino a circa 50 ms; alla scadenza si invia SIGKILL e si attende il processo. Non è prevista la gestione di discendenti, esclusi dal contratto.
- Le date sono secondi Unix in virgola mobile. I retry conservano `next_attempt_at`; la ripresa aspetta solo il residuo. Un tentativo trovato `running` riceve invece il ritardo completo dalla ripresa, oppure diventa `failed` se ha esaurito il limite.
- I log sono `logs/<id-esadecimale>.attempt-N.stdout.log` e il corrispondente stderr. La codifica impedisce traversal e collisioni tra identificativi. I file esistenti non vengono troncati. Un arresto prima della creazione dei log può lasciare un tentativo interrotto senza relativo file.
- `state.json` contiene piano, stati, tentativi, risultati e scadenze. Viene scritto in un temporaneo, sincronizzato e rinominato atomicamente, sincronizzando anche la directory.
- `events.jsonl` registra stato precedente e nuovo, identificativo, tentativo, istante e motivo. Include anche lo snapshot completo di ogni transizione: è un diario write-ahead sincronizzato prima dello snapshot. Alla ripresa una transizione confermata nel diario ma non ancora nello snapshot viene recuperata; una coda incompleta viene scartata. Questo privilegia semplicità e robustezza rispetto alle dimensioni del diario.
- Un lock Unix impedisce due runner simultanei nella stessa RUN_DIR. La directory è considerata fidata e non deve essere modificata durante l'esecuzione.
- stdout contiene soltanto un rapporto JSON. Codice 0 esclusivamente se tutti i lavori sono riusciti, incluso il piano vuoto; codice 1 per fallimenti o errori. Errori infrastrutturali/interruzioni producono un rapporto `status: error`; i processi attivi vengono terminati e attesi, lasciando lo stato recuperabile.

I comandi devono essere non interattivi, non creare processi figli e tollerare eventuali effetti parziali di un tentativo interrotto. Il runner conserva i tentativi e non esegue rollback dei file editoriali.
