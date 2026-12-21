# Meeting poll

Richiede OCaml 5.x, dune 3.x, Dream e Yojson. Con opam:

```sh
opam install dune dream yojson
dune build
dune exec ./server.exe
```

In un altro terminale:

```sh
curl -i -X POST http://127.0.0.1:8080/polls -H 'Content-Type: application/json' -d '{"title":"Riunione","options":[1700003600,1700000000]}'
curl -i -X PUT http://127.0.0.1:8080/polls/1/responses/alice -H 'Content-Type: application/json' -d '{"choices":[1700000000]}'
curl -i -X PUT http://127.0.0.1:8080/polls/1/responses/alice -H 'Content-Type: application/json' -d '{"choices":[1700003600]}'
curl -i http://127.0.0.1:8080/polls/1/results
```

La seconda richiesta PUT sostituisce la prima. Il server conserva i dati solo in memoria.
