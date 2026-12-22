# Inventario strumenti

Richiede OCaml 5.x, dune >= 3.8 e yojson >= 2.0; unix è incluso in OCaml. Implementazione per sistemi POSIX/Linux.

```sh
opam install . --deps-only
dune build
dune exec ./main.exe -- example.json rapporto.json
```

Adattare i percorsi dell'esempio alle installazioni locali. Anche uno strumento assente produce una voce nel rapporto, senza interrompere gli altri.

La configurazione è un array di oggetti con i campi obbligatori `name`, `program`, `args`, `cwd` e `version_stream` (`stdout` oppure `stderr`). Non viene usata una shell né effettuata una ricerca nel PATH: un percorso di programma relativo viene risolto rispetto alla directory di lavoro configurata. Una `cwd` relativa viene risolta rispetto alla directory dell'eseguibile chiamante al momento dell'esecuzione.

`Tool_inventory.run` accetta una `configuration` e restituisce un `report`. Il rapporto JSON è un array nello stesso ordine della configurazione. Ogni voce contiene `name`, `version`, `stdout`, `stderr` e `outcome`. La versione è la prima riga non vuota dello stream selezionato, privata degli spazi ai bordi; è `null` se non disponibile. Viene estratta anche se il processo termina con codice diverso da zero. Gli stream completi non vengono modificati.

`outcome.kind` vale `exited` (con `code`), `signaled` o `stopped` (con `signal`), `launch_error` (con `message`, per esempio directory inesistente o exec fallita), oppure `inventory_error` per errori infrastrutturali. I numeri dei segnali seguono la rappresentazione di Unix in OCaml.

Le esecuzioni sono sequenziali. stdout e stderr vengono raccolti in file temporanei privati e poi caricati in memoria: questo evita deadlock dovuti al riempimento dei pipe. I file vengono eliminati al termine. stdin è `/dev/null`; l'ambiente viene ereditato. Non è previsto un timeout: usare configurazioni fidate con comandi informativi che terminano e non lasciano processi discendenti a scrivere sugli stream.

L'eseguibile restituisce 0 se il rapporto è stato scritto, anche quando alcuni strumenti falliscono; 2 per uso/configurazione non validi e 1 per altri errori globali.
