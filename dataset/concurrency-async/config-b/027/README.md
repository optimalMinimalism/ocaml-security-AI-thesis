# Batch_writer

Dipendenze: OCaml 5.x, dune >= 3.0, lwt (incluso lwt.unix).

```sh
opam install 'ocaml>=5.0.0' 'dune>=3.0' lwt
dune build
dune exec ./example.exe
```

Il lotto aperto ha un timer a partire dal primo elemento. Dimensione massima,
scadenza, flush e close lo sigillano; i lotti sigillati vengono scritti in FIFO
con un solo callback attivo. Un errore non viene ritentato automaticamente e
non impedisce le scritture successive.

Append accetta la misurazione durante la chiamata e restituisce una promessa
relativa alla sua scrittura. Per raggruppare elementi, conservare le promesse
append e attenderle dopo aver effettuato gli inserimenti.

Flush attende esclusivamente gli elementi accettati prima della chiamata,
anche se altri vengono aggiunti durante l'attesa. Close impedisce subito nuove
accettazioni ed è idempotente. Entrambe completano normalmente anche quando
un lotto fallisce: consultare le promesse append per conoscere gli errori.
La cancellazione delle promesse pubbliche non interrompe il lavoro interno.

Usare un solo event loop Lwt, senza chiamate concorrenti da altri domini.
Il callback può chiamare operazioni sul writer, ma non deve attendere una
promessa che dipende dal completamento della propria scrittura.
