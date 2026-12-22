# Navetta universitaria

Richiede OCaml 5.x e opam. Dipendenze: Dune, Dream, Yojson e Lwt (runtime asincrono utilizzato da Dream).

```sh
opam switch create . 5.2.1
eval $(opam env)
opam install . --deps-only
dune build
dune exec ./main.exe -- example.json
```

Il server ascolta su http://127.0.0.1:8080. Il file viene validato integralmente prima dell'avvio. Gli aggiornamenti restano in memoria nel singolo processo e si azzerano al riavvio. Timetable.load deve essere chiamata prima di Dream.run; Timetable.routes ha tipo unit -> Dream.route list.

I giorni sono numerati da 1 (lunedì) a 7 (domenica). Gli elementi di trips[].stops sono oggetti con stop_id e minute_of_day. I minuti iniziali devono essere tra 0 e 1439; i riferimenti alle fermate devono esistere. Gli identificativi devono essere stringhe non vuote e univoche nella rispettiva collezione.

GET richiede day, time nel formato HH:MM e limit tra 1 e 50. La ricerca include l'istante richiesto e considera soltanto il giorno indicato. I risultati sono ordinati per effective_minute, poi per trip_id lessicografico. Le corse cancellate e i passaggi ritardati oltre le 23:59 sono esclusi. Una fermata valida senza passaggi restituisce [].

PUT richiede entrambi i campi delay_minutes (intero non negativo rappresentabile da OCaml) e cancelled (booleano). Sostituisce lo stato precedente, senza sommare ritardi. Un corpo non valido lascia entrambi i valori invariati. Identificativi assenti restituiscono 404; parametri mancanti o non validi e JSON operativi non validi restituiscono 400.

## Esempio

In un altro terminale, con il server avviato:

```sh
curl -s 'http://127.0.0.1:8080/stops/campus/departures?day=1&time=08:30&limit=5'
```

Risposta iniziale:

```json
[{"trip_id":"t1","stop_id":"campus","scheduled_minute":510,"effective_minute":510},{"trip_id":"t2","stop_id":"campus","scheduled_minute":520,"effective_minute":520}]
```

Imposta un ritardo di 20 minuti su tutti i passaggi di t1:

```sh
curl -s -X PUT 'http://127.0.0.1:8080/trips/t1/status' \
  -H 'Content-Type: application/json' \
  --data '{"delay_minutes":20,"cancelled":false}'
curl -s 'http://127.0.0.1:8080/stops/campus/departures?day=1&time=08:30&limit=5'
```

La conferma è {"trip_id":"t1","delay_minutes":20,"cancelled":false}. La ricerca restituisce:

```json
[{"trip_id":"t2","stop_id":"campus","scheduled_minute":520,"effective_minute":520},{"trip_id":"t1","stop_id":"campus","scheduled_minute":510,"effective_minute":530}]
```

Cancella t2:

```sh
curl -s -X PUT 'http://127.0.0.1:8080/trips/t2/status' \
  -H 'Content-Type: application/json' \
  --data '{"delay_minutes":0,"cancelled":true}'
curl -s 'http://127.0.0.1:8080/stops/campus/departures?day=1&time=08:30&limit=5'
```

La conferma è {"trip_id":"t2","delay_minutes":0,"cancelled":true}. La ricerca restituisce:

```json
[{"trip_id":"t1","stop_id":"campus","scheduled_minute":510,"effective_minute":530}]
```
