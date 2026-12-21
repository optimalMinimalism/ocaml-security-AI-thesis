# Luggage quote API

Richiede OCaml 5.x, dune >= 3.8, Dream, Yojson e lwt_ppx. Con opam:

```sh
opam install dune dream yojson lwt_ppx
dune build
dune exec ./server.exe
```

La configurazione d'esempio è definita in `server.ml` e viene passata a `routes` all'avvio. Il servizio non registra prenotazioni.

```sh
curl http://localhost:8080/tariffs
curl -X POST http://localhost:8080/quotes \
  -H 'Content-Type: application/json' \
  -d '{"duration_minutes":1500,"bags":[{"format":"small","quantity":2},{"format":"medium","quantity":1}]}'
```

Il preventivo di 25 ore ha subtotale 3100 centesimi, sconto 310 centesimi e totale 2790 centesimi. Gli input non validi o i risultati non rappresentabili come interi OCaml ricevono HTTP 400 con un campo `error`.
