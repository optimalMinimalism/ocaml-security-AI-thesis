# File follower

Dipendenze: OCaml 5.x, dune >= 3.11, Lwt >= 5.7; la libreria dune utilizzata è `lwt.unix`.

Installazione ed esecuzione:

```sh
opam install . --deps-only
 dune exec ./demo.exe
```

La dimostrazione crea un file temporaneo, aggiunge una riga completa e una incompleta, completa quest'ultima con una seconda scrittura, attende entrambi i callback e arresta il monitoraggio. Infine elimina il file.

Output:

```text
Riga: prima riga
Riga: riga incompleta
```

`File_follower.start ~path ~interval ~on_line` restituisce una promessa dell'handle. `handle.stop ()` richiede la terminazione e attende la chiusura; `handle.finished` permette di osservarne l'esito. Il callback viene eseguito in sequenza e i suoi errori terminano il monitoraggio.

Ogni controllo confronta dispositivo e inode del percorso con il descrittore corrente. Se cambiano, apre il file nuovo e scarta la riga incompleta. Se la dimensione del file aperto è inferiore alla posizione letta, torna all'inizio e scarta la riga incompleta. Un percorso temporaneamente assente viene ricontrollato dopo l'intervallo configurato.

Ogni ciclo legge fino alla dimensione osservata all'inizio della lettura. Il tempo dei callback si aggiunge all'intervallo fra controlli. Modifiche interamente avvenute fra due osservazioni, come un troncamento seguito da ricrescita oltre la posizione letta, possono non essere riconosciute.

Le righe sono sequenze di byte separate da LF: LF viene rimosso, mentre CR ed eventuali byte non UTF-8 vengono conservati. La parte finale senza LF non viene consegnata. Un callback non deve attendere lo stop del proprio follower, poiché lo stop attende il completamento del callback stesso.
