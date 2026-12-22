# Liveness

Requisiti: OCaml 5.x e Dune >= 2.9. L'unica libreria OCaml utilizzata è la libreria standard; non servono pacchetti aggiuntivi.

Esecuzione dalla directory del progetto:

```sh
dune exec ./demo.exe
```

Il file `demo.ml` mostra come costruire una funzione e chiamare `Liveness.analyze`. L'esempio comprende il ciclo `loop -> body -> loop`, la biforcazione da `loop` verso `body` oppure `exit` e un blocco irraggiungibile.

L'assegnazione `body:0` a `unused` viene segnalata perché `unused` non è viva immediatamente dopo l'istruzione. L'assegnazione a `n` in `body:2` resta viva grazie al ritorno del ciclo. Per `unreachable`, USE e DEF valgono entrambi `{x}`, mentre i risultati di liveness sono assenti.

Il report conserva l'ordine dei blocchi nell'input. Gli insiemi sono `Set.Make(String)` e la stampa usa `VarSet.elements`, quindi i nomi delle variabili sono ordinati lessicograficamente. Gli indici delle istruzioni partono da zero ed escludono il terminatore.

Il punto fisso parte da insiemi vuoti ed esegue, solo sui blocchi raggiungibili:

```text
LIVE_OUT[B] = unione di LIVE_IN[S] per ogni successore S
LIVE_IN[B]  = USE[B] unione (LIVE_OUT[B] meno DEF[B])
```

USE include anche gli usi del terminatore che precedono qualsiasi definizione della stessa variabile nel blocco. Le uscite Return hanno LIVE_OUT vuoto. Nel calcolo per istruzione, gli usi del terminatore vengono aggiunti a LIVE_OUT prima della scansione all'indietro. Pertanto una variabile usata da Return può essere viva dopo l'ultima istruzione anche se LIVE_OUT è vuoto.

La segnalazione delle assegnazioni non modifica la funzione e non implica l'eliminazione ricorsiva di altre assegnazioni.
