# Rivista

Richiede OCaml 5.x, Dune 3.x, Dream, Yojson, Ptime e Lwt. Per esempio, con opam:

```sh
opam install dune dream yojson ptime lwt
dune build
dune exec ./main.exe
```

Il server usa la porta predefinita di Dream, 8080. I dati sono in memoria e si perdono al riavvio. I campi testuali devono essere stringhe non vuote. Eseguire il seguente esempio su un server appena avviato; l'identificativo creato sarà 1.

```sh
curl -s -X POST localhost:8080/articles -H 'Content-Type: application/json' -d '{"title":"Prima versione","body":"Testo originale"}'
curl -s -X POST localhost:8080/articles/1/review -H 'Content-Type: application/json' -d '{"reviewers":["anna"]}'
curl -s -X PUT localhost:8080/articles/1/reviews/anna -H 'Content-Type: application/json' -d '{"version":1,"decision":"approve"}'
curl -s -X PUT localhost:8080/articles/1/schedule -H 'Content-Type: application/json' -d '{"publish_at":"2026-12-22T09:00:00Z"}'
curl -s -X POST localhost:8080/publication-runs -H 'Content-Type: application/json' -d '{"now":"2026-12-22T09:00:00Z"}'
curl -s localhost:8080/public/articles
curl -s -X PUT localhost:8080/articles/1/content -H 'Content-Type: application/json' -d '{"title":"Seconda versione","body":"Nuovo testo"}'
curl -s -X POST localhost:8080/articles/1/review -H 'Content-Type: application/json' -d '{"reviewers":["anna"]}'
curl -s -X PUT localhost:8080/articles/1/reviews/anna -H 'Content-Type: application/json' -d '{"version":2,"decision":"changes_requested"}'
curl -s -X POST localhost:8080/articles/1/review -H 'Content-Type: application/json' -d '{"reviewers":["anna"]}'
curl -s -X PUT localhost:8080/articles/1/reviews/anna -H 'Content-Type: application/json' -d '{"version":2,"decision":"approve"}'
curl -s -X PUT localhost:8080/articles/1/schedule -H 'Content-Type: application/json' -d '{"publish_at":"2026-12-23T09:00:00Z"}'
curl -s localhost:8080/public/articles
curl -s -X POST localhost:8080/publication-runs -H 'Content-Type: application/json' -d '{"now":"2026-12-23T09:00:00Z"}'
curl -s localhost:8080/public/articles
curl -s localhost:8080/articles/1
```
