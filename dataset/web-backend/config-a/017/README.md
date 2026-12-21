# Spese condivise

Richiede OCaml 5.x, dune 3.8 o successivo, Dream, Lwt e Yojson. Con opam:

```sh
opam install dune dream lwt yojson
dune build main.exe
dune exec ./main.exe
```

Il server ascolta sulla porta 8080 e parte con un archivio vuoto. In un altro terminale:

```sh
curl -i -X POST http://localhost:8080/trips \
  -H 'Content-Type: application/json' \
  -d '{"title":"Gita","participants":["Anna","Bruno","Carla"]}'

curl -i -X POST http://localhost:8080/trips/1/expenses \
  -H 'Content-Type: application/json' \
  -d '{"description":"Pranzo","amount_cents":100,"payer":"Anna","beneficiaries":["Anna","Bruno","Carla"]}'

curl -i http://localhost:8080/trips/1
curl -i http://localhost:8080/trips/1/balances
```

Il riepilogo assegna 34 centesimi ad Anna e 33 ciascuno a Bruno e Carla. I saldi sono rispettivamente 66, -33 e -33 centesimi.
