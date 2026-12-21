# command_sampler

Implementazione per sistemi POSIX con OCaml 5.x, Dune >= 3.0, unix e yojson. Serve un compilatore C per il piccolo adattatore dell'orologio monotono POSIX. unix è incluso in OCaml.

Installazione e utilizzo, dalla directory del progetto:

```sh
opam install 'ocaml>=5.0.0' 'dune>=3.0' yojson
dune build
 dune exec ./command_sampler.exe -- example.json
```

Il primo comando viene avviato immediatamente. L'intervallo inizia dopo la raccolta completa del campione e la scrittura dello storico; non viene applicato dopo l'ultimo campione. Il comando viene eseguito direttamente, senza shell. stdin è /dev/null. Il programma diagnostico deve essere un singolo processo senza figli.

Ogni riga dello storico contiene indice del campione nell'esecuzione corrente, istante Unix di avvio, durata misurata con orologio monotono, stdout, stderr, esito e changed. stdout e stderr sono stringhe Base64, come indicato da stream_encoding: questo conserva esattamente qualsiasi sequenza di byte, compresi output non UTF-8. Per esempio, lo stdout dimostrativo è ZGlhZ25vc3RpY19kZW1vOiBvawo=.

stdout e stderr vengono drenati contemporaneamente tramite pipe non bloccanti e select. L'output viene conservato integralmente in memoria: la memoria necessaria dipende dalla quantità prodotta. La durata comprende l'avvio e termina quando viene osservata la conclusione del processo; il polling dello stato avviene al massimo ogni 50 ms. Alla scadenza viene inviato SIGKILL e il processo viene raccolto con waitpid. I timestamp civili usano l'orologio di sistema, mentre timeout e intervalli usano CLOCK_MONOTONIC.

Gli esiti sono success, exit_code, signal, launch_error e timeout. Per signal, ocaml_signal usa la rappresentazione dei segnali di OCaml. changed confronta i byte esatti dello stdout dei successi della sola esecuzione corrente. Il primo successo, i fallimenti e i timeout hanno changed=null. Un errore non modifica il riferimento di confronto.

Il riepilogo è un oggetto JSON su stdout. failures conta errori di avvio, uscite non zero e segnali; timeouts è un conteggio separato. changes conta solo i confronti riusciti che rilevano una differenza. L'esempio produce tre successi e zero cambiamenti. Errori di configurazione o dello storico terminano il monitor con codice non zero e un messaggio su stderr. Lo storico deve essere dedicato al monitor, senza altri scrittori concorrenti, e deve contenere righe complete se già esistente.
