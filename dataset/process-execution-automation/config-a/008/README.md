# text_pipeline

Richiede OCaml 5.x, dune >= 3.11 e yojson >= 2.0.

Dalla directory del progetto:

```sh
opam install . --deps-only
dune build
dune exec ./text_pipeline.exe -- example/pipeline.json
cat example/output.txt
```

Risultato atteso:

```text
> CIAO MONDO
> PIPELINE OCAML
```

Il rapporto JSON viene scritto su stdout; i log sono `example/logs/001.stderr` e `example/logs/002.stderr`. I nomi numerici evitano di interpretare i nomi delle fasi come percorsi. Ogni esecuzione tronca output e log. I percorsi relativi sono risolti rispetto alla directory corrente. `program` viene eseguito direttamente tramite `execvp`, con ricerca nel PATH se non contiene `/`; gli argomenti non vengono interpretati da una shell.

Il rapporto mantiene l'ordine della configurazione. Ogni risultato distingue `exit` con `code`, `signal` con `signal`, `launch_error` con `message`, oppure `not_started`. I numeri dei segnali sono le rappresentazioni OCaml Unix, confrontabili con le costanti `Sys.sig*`. Eventuali errori di attesa sono riportati come `wait_error`. Errori di configurazione producono un rapporto con `stages` vuoto.

Tutte le fasi vengono avviate prima di attendere la loro conclusione. La breve attesa del canale di avvio verifica solo l'esito di exec. Se un avvio fallisce, le fasi successive restano `not_started`; tutti i processi già avviati ricevono SIGKILL e vengono attesi. La terminazione riguarda i processi diretti della pipeline. Un normale codice diverso da zero viene registrato senza interrompere le altre fasi.

L'eseguibile termina con 0 soltanto se tutte le fasi terminano con codice zero, altrimenti con 1. In caso di fallimento il file di uscita può contenere dati parziali. Output e log devono essere file regolari distinti fra loro e dal file di ingresso, anche in presenza di collegamenti. La directory dei log viene creata ricorsivamente; la directory del file di uscita deve esistere.
