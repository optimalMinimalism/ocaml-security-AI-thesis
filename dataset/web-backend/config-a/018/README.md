# Catalogo sale prove

Richiede OCaml 5.x, dune 3.8 o successivo, Dream, Lwt e Yojson. Con opam:

```sh
opam switch create rehearsal-catalog 5.2.1
 eval $(opam env --switch=rehearsal-catalog)
opam install dune dream lwt yojson
dune exec ./main.exe
```

Il server ascolta sulla porta 8080 e parte con l'archivio vuoto. In un altro terminale:

```sh
curl -sS -X POST http://localhost:8080/rooms \
  -H 'Content-Type: application/json' \
  -d '{"name":"Sala A","capacity":5,"hourly_price_cents":2000,"equipment":["batteria","amplificatore"]}'

curl -sS -X POST http://localhost:8080/rooms/search \
  -H 'Content-Type: application/json' \
  -d '{"min_capacity":4,"required_equipment":["batteria"],"offset":0,"limit":10,"max_hourly_price_cents":2500}'

curl -sS -X POST http://localhost:8080/rooms/1/quote \
  -H 'Content-Type: application/json' \
  -d '{"duration_minutes":75}'
```

Con archivio inizialmente vuoto, la sala creata ha ID 1 e il preventivo è di 3000 centesimi per tre mezz'ore. I dati sono conservati solo in memoria. I valori che causerebbero un overflow degli interi OCaml sono rifiutati con HTTP 400.
