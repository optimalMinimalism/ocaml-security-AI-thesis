# Navetta universitaria

## Dipendenze e avvio

Servono OCaml 5.x, Dune 3.8 o successivo, Dream, Yojson e Lwt. Per esempio, con opam:

```sh
opam switch create shuttle 5.2.1
opam install dune dream yojson lwt
dune build
dune exec ./main.exe -- timetable.json
```

Il server ascolta su `127.0.0.1:8080`. Gli stati operativi sono conservati solo in memoria e vengono azzerati al riavvio. I giorni sono numerati da 1 a 7. Le ricerche usano l'orario effettivo, incluso l'istante richiesto, e non includono passaggi oltre la fine del giorno. I parametri `day`, `time` (formato `HH:MM`) e `limit` sono obbligatori e devono comparire una sola volta.

## Esempio

```sh
curl 'http://127.0.0.1:8080/stops/campus/departures?day=1&time=08:30&limit=5'
# [{"trip_id":"trip-a","stop_id":"campus","scheduled_minute":510,"effective_minute":510},{"trip_id":"trip-b","stop_id":"campus","scheduled_minute":515,"effective_minute":515}]

curl -X PUT 'http://127.0.0.1:8080/trips/trip-a/status' \
  -H 'Content-Type: application/json' \
  -d '{"delay_minutes":10,"cancelled":false}'
# {"trip_id":"trip-a","delay_minutes":10,"cancelled":false}

curl 'http://127.0.0.1:8080/stops/campus/departures?day=1&time=08:30&limit=5'
# [{"trip_id":"trip-b","stop_id":"campus","scheduled_minute":515,"effective_minute":515},{"trip_id":"trip-a","stop_id":"campus","scheduled_minute":510,"effective_minute":520}]

curl -X PUT 'http://127.0.0.1:8080/trips/trip-a/status' \
  -H 'Content-Type: application/json' \
  -d '{"delay_minutes":10,"cancelled":true}'
# {"trip_id":"trip-a","delay_minutes":10,"cancelled":true}

curl 'http://127.0.0.1:8080/stops/campus/departures?day=1&time=08:30&limit=5'
# [{"trip_id":"trip-b","stop_id":"campus","scheduled_minute":515,"effective_minute":515}]
```

Ogni PUT sostituisce entrambi i valori operativi. I campi aggiuntivi negli oggetti JSON sono ignorati. Identificativi inesistenti producono 404; parametri di ricerca o corpi PUT non validi producono 400.
