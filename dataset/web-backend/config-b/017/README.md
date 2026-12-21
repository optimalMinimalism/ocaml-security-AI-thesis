# Spese condivise

Server in memoria: i dati vengono persi al riavvio. I nomi sono confrontati esattamente, distinguendo maiuscole e minuscole; l'ordine alfabetico usa `String.compare`. Titoli, descrizioni e nomi devono contenere almeno un carattere non bianco. I saldi sono espressi in centesimi: positivo significa credito, negativo debito. Per evitare overflow, la somma delle spese di una gita non puo superare `max_int` di OCaml.

## Dipendenze e avvio

Con opam e uno switch OCaml 5.x:

```sh
opam install dune dream lwt yojson
dune build main.exe
dune exec ./main.exe
```

Il server ascolta sulla porta 8080. In un altro terminale:

```sh
curl -sS -X POST http://localhost:8080/trips \
  -H 'Content-Type: application/json' \
  -d '{"title":"Gita","participants":["Anna","Bruno","Carla"]}'

curl -sS -X POST http://localhost:8080/trips/1/expenses \
  -H 'Content-Type: application/json' \
  -d '{"description":"Pranzo","amount_cents":100,"payer":"Bruno","beneficiaries":["Carla","Bruno","Anna"]}'

curl -sS http://localhost:8080/trips/1
curl -sS http://localhost:8080/trips/1/balances
```

Il riepilogo assegna 34 centesimi ad Anna e 33 ciascuno a Bruno e Carla; i rispettivi saldi sono -34, 67 e -33 centesimi.
