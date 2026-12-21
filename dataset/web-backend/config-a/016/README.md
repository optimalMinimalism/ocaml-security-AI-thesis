# Biblioteca: oggetti smarriti

Richiede OCaml 5.x, opam, dune, Dream, Lwt e Yojson. In uno switch opam con OCaml 5:

```sh
opam install dune dream lwt yojson
dune build main.exe
dune exec ./main.exe
```

Il server ascolta sulla porta 8080. L'archivio è in memoria e viene azzerato al riavvio.

```sh
curl -X POST http://localhost:8080/objects \
  -H 'Content-Type: application/json' \
  -d '{"description":"Ombrello blu","category":"accessori","location":"sala lettura","found_date":"2026-12-20"}'
curl -X POST http://localhost:8080/objects/1/return \
  -H 'Content-Type: application/json' \
  -d '{"recipient":"Mario Rossi","returned_date":"2026-12-21"}'
curl http://localhost:8080/objects/1
curl 'http://localhost:8080/objects?category=accessori'
curl http://localhost:8080/summary
```

La scheda usa il campo `return`, nullo fino alla restituzione. Il riepilogo è un array ordinato per categoria, con i campi `category`, `available` e `returned`.
