# Archivio oggetti smarriti

Server in memoria: i dati e gli identificativi vengono azzerati al riavvio. Richiede OCaml 5.x, Dune, Dream, Lwt e Yojson.

## Installazione e avvio

```sh
opam switch create library-objects 5.2.1
 eval "$(opam env --switch=library-objects)"
opam install . --deps-only
dune build main.exe
dune exec ./main.exe
```

Il server ascolta sulla porta 8080. In un altro terminale:

```sh
curl -sS -X POST http://localhost:8080/objects \
  -H 'Content-Type: application/json' \
  -d '{"description":"Ombrello blu","category":"ombrelli","location":"sala lettura","found_date":"2026-12-20"}'

curl -sS -X POST http://localhost:8080/objects/1/return \
  -H 'Content-Type: application/json' \
  -d '{"recipient":"Mario Rossi","returned_date":"2026-12-21"}'

curl -sS http://localhost:8080/objects/1
curl -sS 'http://localhost:8080/objects?category=ombrelli'
curl -sS http://localhost:8080/summary
```

`GET /objects` restituisce un array di schede; i parametri facoltativi `category` e `location` sono confrontati esattamente. Le schede includono `return`, nullo oppure contenente `recipient` e `returned_date`. `GET /summary` restituisce un array ordinato per categoria, con i campi `category`, `available` e `returned`. Un archivio vuoto produce array vuoti. Le date devono essere date gregoriane valide nel formato `YYYY-MM-DD`.
