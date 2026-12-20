# Room

Richiede OCaml 5.x, dune e Lwt (libreria `lwt.unix`).

Con uno switch OCaml 5.x attivo:

```sh
opam install . --deps-only
opam exec -- dune exec ./main.exe
```

L'esempio verifica FIFO, rilascio idempotente, rifiuto delle richieste alla chiusura e rilascio delle prenotazioni dopo la chiusura.

Le operazioni devono essere invocate nello stesso dominio Lwt. Una prenotazione viene assegnata quando i posti sono riservati, prima dell'esecuzione delle continuazioni della promessa: una successiva chiusura non revoca tale assegnazione. Le richieste ancora in coda vengono invece risolte con `Error Closed`.
