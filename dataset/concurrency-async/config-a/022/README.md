# Playlist asincrona

Richiede OCaml 5.x, dune, lwt.unix e mtime.clock.os. I pacchetti opam corrispondenti sono `dune`, `lwt` e `mtime`.

Da una shell con uno switch OCaml 5.x attivo:

```sh
opam install . --deps-only
opam exec -- dune exec ./main.exe
```

L'esempio accoda due brani, mette in pausa il primo conservandone il residuo, riprende la riproduzione, lascia completare il primo e salta il secondo.

Tutte le chiamate devono avvenire sullo stesso ciclo eventi Lwt, senza accessi concorrenti da altri domini. La callback è sincrona, non solleva eccezioni e non rientra nel lettore. Gli identificatori dei brani devono essere univoci e le durate finite e positive.

In pausa il prossimo brano viene selezionato, ma Started viene notificato soltanto alla ripresa; ogni brano riceve Started al massimo una volta. Empty viene notificato soltanto quando il completamento o il salto dell'ultimo brano rende vuota la playlist.

I timer sono cancellati quando si sospende o si sostituisce il brano. Il residuo viene calcolato con Mtime; i risvegli Lwt servono soltanto a richiamare il lettore. Se il ciclo eventi è occupato, il completamento viene notificato al primo aggiornamento utile e il successivo brano comincia in quel momento. Le callback devono quindi essere brevi per mantenere tempestive le notifiche.
