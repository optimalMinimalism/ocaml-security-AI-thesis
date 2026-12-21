# Playlist

Richiede OCaml 5.x, dune, lwt e mtime. Le librerie collegate sono `lwt.unix` e `mtime.clock.os`.

```sh
opam install . --deps-only
dune exec ./main.exe
```

L'esempio accoda due brani, sospende il primo, mostra che il residuo non cambia durante la pausa, riprende e salta il primo. Il secondo termina automaticamente emettendo `Finished` e `Empty`.

Tutti i comandi e la callback vengono eseguiti sullo stesso ciclo Lwt, senza domini o thread aggiuntivi. La callback deve essere breve, non sollevare eccezioni e non invocare comandi sul lettore.

Un brano selezionato durante la pausa rimane fermo; `Started` viene emesso soltanto al primo avvio effettivo, non alle riprese successive. Un salto durante la pausa seleziona il prossimo brano senza avviarlo. Gli id sono univoci per tutta la vita del lettore.

Prima di applicare un comando valido o restituire uno snapshot vengono registrate eventuali scadenze già trascorse. Quindi un salto arrivato dopo una scadenza si applica al nuovo brano corrente. Il tempo eventualmente trascorso oltre una scadenza non viene sottratto al brano successivo: il suo avvio coincide con la consegna di `Started`. Come per ogni timer Lwt, callback e completamenti possono essere ritardati se il ciclo eventi è occupato.
