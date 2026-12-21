# Servizio tornei

Il servizio usa OCaml 5.x, Dune, Dream, Lwt e Yojson. I dati sono mantenuti solo in memoria e vengono persi all'arresto. I nomi delle squadre e i codici sono confrontati esattamente, distinguendo maiuscole e minuscole; stringhe vuote o composte soltanto da spazi non sono ammesse.

Installare le dipendenze in uno switch opam con OCaml 5.x, quindi avviare:

```sh
opam install dune dream lwt yojson
dune exec ./main.exe
```

Il server ascolta sulla porta 8080. In un altro terminale, con archivio inizialmente vuoto:

```sh
curl -i -X POST http://localhost:8080/tournaments \
  -H 'Content-Type: application/json' \
  -d '{"name":"Coppa","teams":["Alfa","Beta","Gamma"]}'

curl -i -X POST http://localhost:8080/tournaments/1/matches \
  -H 'Content-Type: application/json' \
  -d '{"code":"m1","home_team":"Alfa","away_team":"Beta","home_goals":2,"away_goals":1}'

curl -i -X PUT http://localhost:8080/tournaments/1/matches/m1 \
  -H 'Content-Type: application/json' \
  -d '{"home_goals":1,"away_goals":1}'

curl -i http://localhost:8080/tournaments/1/standings
```

L'esempio presume che il torneo creato abbia identificativo 1. I codici usati negli URL devono essere codificati come componenti di URL quando contengono caratteri speciali.
