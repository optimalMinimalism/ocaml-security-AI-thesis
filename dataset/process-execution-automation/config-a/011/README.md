# workflow_runner

Richiede OCaml 5.x, dune >= 3.8 e yojson >= 2.0; unix è incluso con OCaml.

```sh
opam install . --deps-only
dune build
# Eseguire dalla directory del progetto, inizialmente senza right.marker.
dune exec workflow_runner -- example-plan.json example-run
# Ripresa dello stesso flusso:
dune exec workflow_runner -- example-plan.json example-run --resume
```

Il lavoro common genera una risorsa condivisa. left e right dipendono da common e possono partire contemporaneamente. right fallisce al primo tentativo, conserva un marcatore e riesce al secondo. package attende entrambi i rami. Il codice di uscita è zero solo se tutti i lavori sono succeeded, anche per un piano vuoto.

Per osservare una ripresa durante l'attesa di retry, interrompere il runner dopo il primo fallimento di right e rilanciare con --resume. Prima della ripresa tutti i vecchi processi devono essere terminati, come richiesto dal contratto. Una ripresa di un flusso già completato stampa nuovamente il rapporto senza rilanciare i lavori.

RUN_DIR nuovo deve essere assente o vuoto. Un solo runner alla volta può usare una directory. I percorsi cwd relativi sono risolti rispetto alla directory dalla quale viene avviato il runner; i programmi relativi sono risolti dopo il cambio di directory del figlio. Riavviare dalla stessa directory, oppure usare percorsi assoluti. Il programma viene avviato con execvp, senza shell; stdin è /dev/null.

state.json contiene piano, stati, tentativi consumati, risultati, tempi e prossimo istante di retry. La sostituzione avviene tramite scrittura completa, fsync e rename di state.json.tmp nella stessa directory. events.jsonl registra le transizioni prima dello snapshot: un arresto fra append e rename può lasciare una transizione nel diario non ancora presente nello snapshot. Lo snapshot è l'autorità per la ripresa. Come per qualsiasi lancio di comandi esterni, un arresto non rende atomici gli effetti dei programmi e lo stato del runner; i comandi dovrebbero tollerare un tentativo interrotto.

Gli istanti sono secondi Unix, inclusi quelli di retry persistiti; l'orologio di sistema deve restare stabile durante l'esecuzione. Il controllo dei processi avviene ogni circa 20 ms. Il timeout invia SIGKILL e attende il processo. I processi dimostrativi, come quelli previsti dal contratto, non generano figli.

I nomi dei log sono ID codificato byte per byte in esadecimale, numero di tentativo e stdout/stderr. I log vengono creati senza sovrascrivere file esistenti. Il rapporto JSON su stdout distingue exit con codice, signal, timeout, launch_error e interrupted per ogni tentativo. Un errore strutturale produce un rapporto con state=error prima dell'avvio di processi. Per ripetere da zero l'esempio usare una nuova directory di esecuzione e rimuovere manualmente i prodotti dimostrativi, incluso right.marker.
