# File_follower

Dipendenze: OCaml 5.x, dune >= 3.8, lwt >= 5.6 (libreria `lwt.unix`).

```sh
opam install . --deps-only
dune build
dune exec ./demo.exe
```

Il demo crea un file temporaneo, aggiunge una riga completa e una riga in due parti, attende tre callback, arresta il monitor e rimuove il file.

Output:

```text
riga: inizio
riga: seconda
riga: parziale
```

API:

```ocaml
let follower =
  File_follower.start ~path:"app.log" ~interval:0.2
    ~on_line:(fun line -> Lwt_io.printl line)

(* Alla chiusura dell'applicazione: *)
let shutdown () = follower.stop ()
```

Il monitor legge al massimo fino alla dimensione osservata nel controllo corrente, poi attende l'intervallo: un produttore continuo non impedisce i controlli successivi. La pressione del callback rallenta intenzionalmente la lettura; non esiste una coda illimitata di righe complete. Una singola riga incompleta può invece crescere senza limite.

Un percorso temporaneamente assente non chiude il descrittore corrente e non provoca letture da esso. Al ritorno del percorso, dispositivo e inode determinano se riprendere o riaprire. Ogni nuova apertura viene verificata con `fstat`, anche se il percorso cambia tra `stat` e `open`.

Come richiesto, il troncamento è rilevato soltanto quando la dimensione osservata è inferiore alla posizione letta. Un troncamento seguito da ricrescita tra due controlli può quindi risultare invisibile. Non vengono garantite consegne per dati eliminati prima di essere letti.

`stop` non cancella operazioni o callback già in corso: attende la loro conclusione e la chiusura. Un callback che non termina impedisce quindi anche il completamento di `stop`. Non attendere `stop` o `finished` dall'interno dello stesso callback. Usare il modulo da un singolo dominio/event loop Lwt.
