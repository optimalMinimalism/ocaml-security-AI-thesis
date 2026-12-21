# command_sampler

Richiede OCaml 5.x, Dune >= 3.0 e Yojson. Le librerie collegate sono `unix` (distribuita con OCaml) e `yojson`.

```sh
opam install 'ocaml>=5.0.0' 'dune>=3.0' yojson
dune build
./_build/default/command_sampler.exe example.json
```

Eseguire dalla directory del progetto: i percorsi relativi sono risolti rispetto alla directory corrente. Nessuna shell viene utilizzata. `args` non include il nome del programma; stdin è `/dev/null`.

Il comando dimostrativo stampa il proprio PID su stdout e un messaggio su stderr. Ogni esecuzione aggiunge tre record a `history.jsonl` e stampa un riepilogo JSON. `failures` esclude i timeout, conteggiati separatamente. `changes` conta esclusivamente i successi con stdout diverso dal precedente successo della stessa esecuzione del sampler.

Lo storico viene aperto in append, senza leggere i record precedenti; deve essere un file JSON Lines valido, con newline finale se non vuoto. Ogni record viene scaricato sul file prima del campione successivo. Usare un solo writer per file.

`started_at` è un timestamp Unix in secondi; `duration_seconds` include avvio, attesa e raccolta dei flussi. Il timeout usa SIGKILL e attende la raccolta del processo. I due flussi vengono letti mediante pipe non bloccanti e `select`, anche quando producono dati contemporaneamente. Il comando non deve generare processi figli.

Per conservare anche output binario, ogni byte di stdout/stderr è rappresentato dal carattere Unicode U+0000–U+00FF corrispondente (`output_encoding: byte-to-U+00XX`). Dopo il parsing JSON, la codifica Latin-1 della stringa restituisce i byte originali. Il confronto avviene direttamente sui byte originali.

Questa implementazione Unix usa `Unix.gettimeofday`: modifiche dell'orologio di sistema possono influenzare timeout, durate e intervalli. L'output è conservato integralmente in memoria: dimensionare i comandi diagnostici di conseguenza. Errori di configurazione o scrittura interrompono il sampler con stato 1; gli esiti negativi dei comandi sono invece registrati e non interrompono il campionamento.
