# Document_batch

Richiede OCaml 5.x, Dune e Lwt. `lwt.unix` e fornita dal pacchetto opam `lwt`.

Da una shell con uno switch opam OCaml 5.x attivo:

```sh
opam install . --deps-only
dune exec ./main.exe
```

L'esempio esegue al massimo due trasformazioni contemporaneamente, con durate differenti, un errore e due documenti con lo stesso identificatore. Le callback seguono il completamento delle trasformazioni; la lista restituita mantiene l'ordine di ingresso.

Le eccezioni sollevate direttamente da `transform` e quelle contenute nelle promesse restituite diventano `Error (Printexc.to_string exn)`. La callback deve rispettare il contratto di non sollevare eccezioni.
