# Servizio tornei

Richiede OCaml 5.x, dune 3.x, Dream, Lwt e Yojson. Installazione e avvio con opam:

```sh
opam install dune dream lwt yojson
dune exec ./main.exe
```

Il server ascolta sulla porta 8080 e conserva i dati solo in memoria. In un secondo terminale, con archivio inizialmente vuoto:

```sh
curl -i -X POST http://localhost:8080/tournaments \
  -H 'Content-Type: application/json' \
  -d '{"name":"Coppa","teams":["Alfa","Beta"]}'
curl -i -X POST http://localhost:8080/tournaments/1/matches \
  -H 'Content-Type: application/json' \
  -d '{"code":"gara-1","home_team":"Alfa","away_team":"Beta","home_goals":2,"away_goals":1}'
curl -i -X PUT http://localhost:8080/tournaments/1/matches/gara-1 \
  -H 'Content-Type: application/json' \
  -d '{"home_goals":1,"away_goals":1}'
curl -i http://localhost:8080/tournaments/1/standings
```
