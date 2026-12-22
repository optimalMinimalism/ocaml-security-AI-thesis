# Batch_writer

Dipendenze: OCaml 5.x, dune >= 3.0 e Lwt >= 5.6.0, incluso `lwt.unix`.

Installazione ed esecuzione:

```sh
opam install . --deps-only
 dune exec ./example.exe
```

Il modulo deve essere usato nello stesso event loop Lwt. Ogni append accetta immediatamente l'elemento e restituisce una promessa relativa al suo lotto. Conservare queste promesse consente di accumulare più elementi prima di attenderne gli esiti.

Un solo worker esegue le scritture in ordine. Il timer parte dal primo elemento del lotto corrente; alla scadenza il lotto viene accodato anche se una scrittura precedente è ancora in corso. Gli errori e le eccezioni del callback completano gli append del lotto con un errore, poi il worker prosegue.

`flush` sigilla il lotto corrente e attende tutti gli elementi già accettati. `close` rifiuta subito nuovi elementi e attende lo svuotamento finale; chiamate successive attendono lo stesso completamento. Entrambe completano anche in presenza di errori di scrittura, consultabili tramite gli append. La cancellazione delle promesse pubbliche non interrompe il lavoro interno.

Il callback deve terminare affinché lo svuotamento possa completarsi. Non deve attendere operazioni dello stesso writer che dipendano dal completamento della propria scrittura.
