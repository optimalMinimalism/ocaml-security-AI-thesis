# Catalogo sale prove

Server HTTP in memoria: i dati vengono persi al riavvio. Richiede OCaml 5.x, Dune, Dream, Lwt e Yojson.

## Installazione ed esecuzione

```sh
opam switch create rehearsal-catalog 5.2.1
eval "$(opam env --switch=rehearsal-catalog)"
opam install dune dream lwt yojson
dune build ./main.exe
dune exec ./main.exe
```

Il server ascolta sulla porta 8080. In un altro terminale:

```sh
curl -sS -X POST http://localhost:8080/rooms \
  -H 'Content-Type: application/json' \
  -d '{"name":"Sala A","capacity":5,"hourly_price_cents":2000,"equipment":["batteria","amplificatore"]}'

curl -sS -X POST http://localhost:8080/rooms/search \
  -H 'Content-Type: application/json' \
  -d '{"min_capacity":2,"required_equipment":["batteria"],"offset":0,"limit":10,"max_hourly_price_cents":2500}'

curl -sS -X POST http://localhost:8080/rooms/1/quote \
  -H 'Content-Type: application/json' \
  -d '{"duration_minutes":75}'
```

Su un archivio inizialmente vuoto la sala riceve ID 1; il preventivo contiene 3 unità da mezz'ora e un totale di 3000 centesimi. I valori numerici devono essere interi rappresentabili da OCaml; un preventivo il cui totale non è rappresentabile viene rifiutato con HTTP 400.
