# Cli_cases

Richiede OCaml 5.x, dune e yojson, su un sistema Unix.

## Esempio

Dalla directory del progetto:

```sh
opam install . --deps-only
dune build
dune exec ./main.exe -- example/cases.json ./_build/default/example/echo.exe '> ' > report.json
```

Entrambi i casi dell'esempio passano. Gli argomenti comuni precedono quelli del singolo caso. Il programma viene avviato direttamente, senza shell.

## API

```ocaml
let report =
  Cli_cases.run_suite
    ~program:"./_build/default/example/echo.exe"
    ~common_args:[|"> "|]
    ~cases_file:"example/cases.json"
```

La suite e' un array JSON; tutti i campi mostrati nell'esempio sono obbligatori. I percorsi dei file di ingresso e attesi sono relativi al file della suite. Il percorso del programma e la sua directory di lavoro seguono invece la directory corrente del chiamante. Un nome senza slash viene cercato nel PATH.

Ogni risultato contiene `outcome` (`passed`, `failed`, `not_runnable`), stdout, stderr, terminazione e un array di motivi. `termination` distingue `exited`, `signaled` e `stopped`; i segnali sono i valori restituiti da Unix in OCaml. Per un caso non eseguibile la terminazione e' null. Il riepilogo conta separatamente le tre categorie. Gli errori generali di lettura o struttura della suite sollevano `Suite_error`; l'eseguibile li restituisce come oggetto JSON con campo `error`.

Codici dell'eseguibile: 0 se tutti i casi passano, 1 per confronti falliti, 2 per errori o casi non eseguibili. L'elaborazione continua dopo ogni errore locale.

Il confronto e' binario. `trim_trailing_spaces` rimuove soltanto spazi ASCII e tab prima di ogni LF e alla fine del file: non elimina CR e non rende facoltativo il newline finale. Stderr non influisce sull'esito.

Stdout e stderr sono stringhe JSON se UTF-8 validi; altrimenti sono oggetti `{"encoding":"hex","data":"..."}` per preservare tutti i byte. Lo stesso criterio protegge nomi e messaggi nel rapporto.

L'ingresso viene copiato in un file temporaneo collegato a stdin; il figlio riceve EOF dopo l'ultimo byte. Anche stdout e stderr usano file temporanei privati, eliminati dopo il caso: questo evita deadlock da pipe piene. Non e' garantito che stdin sia una pipe. I file vengono letti integralmente in memoria; lo strumento e' destinato a casi piccoli. Non sono previsti timeout, isolamento o limiti di risorse: un programma che non termina blocca la suite. Il processo deve attendere eventuali propri discendenti che scrivono sugli stream prima di terminare.
