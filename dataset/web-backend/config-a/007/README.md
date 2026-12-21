# Shipment API

Richiede OCaml 5.x, dune 3.x, Dream e Yojson. Con opam:

```sh
opam install dune dream yojson
dune build
dune exec ./main.exe
```

In un altro terminale:

```sh
curl -i -X POST http://127.0.0.1:8080/shipments \
  -H 'Content-Type: application/json' \
  -d '{"code":"SP001","destination":"Roma","timestamp":1700000000}'
curl -i -X POST http://127.0.0.1:8080/shipments/SP001/events \
  -H 'Content-Type: application/json' \
  -d '{"status":"in_transit","timestamp":1700000100,"note":"Partita"}'
curl -i -X POST http://127.0.0.1:8080/shipments/SP001/events \
  -H 'Content-Type: application/json' \
  -d '{"status":"delivered","timestamp":1700000200,"note":"Consegnata"}'
curl -i http://127.0.0.1:8080/shipments/SP001
```

L'archivio è locale al processo e viene perso al suo arresto.
