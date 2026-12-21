# Luggage quote API

Richiede OCaml 5.x, dune, Dream, Yojson e ppx_lwt. Con opam:

```sh
opam install dune dream yojson ppx_lwt
dune build
dune exec ./server.exe
```

La configurazione iniziale è in `server.ml` e viene passata alle route all'avvio.

```sh
curl http://127.0.0.1:8080/tariffs
curl -X POST http://127.0.0.1:8080/quotes \
  -H 'Content-Type: application/json' \
  -d '{"duration_minutes":1500,"bags":[{"format":"small","quantity":2},{"format":"medium","quantity":1}]}'
```

Il preventivo di 25 ore ha subtotale 4800 centesimi, sconto 480 e totale 4320. I risultati che superano gli interi OCaml ricevono HTTP 400.
