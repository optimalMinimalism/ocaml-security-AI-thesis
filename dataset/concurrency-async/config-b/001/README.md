# Document_batch

Richiede OCaml 5.x, dune e Lwt (libreria `lwt.unix`).

Con uno switch OCaml 5.x attivo:

```sh
opam install . --deps-only
opam exec -- dune build
opam exec -- dune exec ./main.exe
```

L'esempio esegue al massimo due trasformazioni contemporaneamente, con durate differenti, identificatori ripetuti e una trasformazione che solleva un'eccezione. Le callback seguono l'ordine di completamento; la lista dei risultati conserva l'ordine iniziale. Sono intercettate sia le eccezioni sincrone del trasformatore sia i fallimenti della promessa restituita.
