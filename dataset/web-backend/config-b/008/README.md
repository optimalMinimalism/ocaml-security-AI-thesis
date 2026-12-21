# Meeting poll API

Richiede OCaml 5.x, Dune 3.8 o successivo, Dream, Yojson e Lwt (dipendenza di Dream, usata direttamente dal modulo). Per esempio, con opam:

```sh
opam switch create meeting-poll 5.2.1
eval "$(opam env)"
opam install dune dream yojson lwt
dune build
dune exec ./server.exe
```

Il server ascolta su `127.0.0.1:8080`. I dati sono conservati solo in memoria e si perdono al riavvio.

Esempio minimo (in un altro terminale):

```sh
curl -i -X POST http://127.0.0.1:8080/polls \
  -H 'Content-Type: application/json' \
  -d '{"title":"Riunione","options":[1700003600,1700000000]}'

curl -i -X PUT http://127.0.0.1:8080/polls/1/responses/anna \
  -H 'Content-Type: application/json' \
  -d '{"choices":[1700000000]}'

# Sostituisce integralmente la risposta precedente.
curl -i -X PUT http://127.0.0.1:8080/polls/1/responses/anna \
  -H 'Content-Type: application/json' \
  -d '{"choices":[1700003600,1700003600]}'

curl -i http://127.0.0.1:8080/polls/1/results
```

L'ultima richiesta restituisce un partecipante, un voto per `1700003600` e nessuno per `1700000000`. Per eliminare la risposta: `curl -i -X DELETE http://127.0.0.1:8080/polls/1/responses/anna`.
