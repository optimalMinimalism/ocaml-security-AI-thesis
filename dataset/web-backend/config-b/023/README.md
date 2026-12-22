# Navetta universitaria

## Dipendenze e avvio

Con opam installato, nella directory del progetto:

```sh
opam switch create . 5.2.1
eval $(opam env)
opam install . --deps-only
dune build
dune exec ./main.exe -- orari.json
```

Il server ascolta su `127.0.0.1:8080`. Usa OCaml 5.x, Dream, Yojson.Basic, Lwt e la libreria standard. Lwt è il runtime asincrono utilizzato da Dream.

## Esempio minimo

In un altro terminale, con il server appena avviato:

```sh
curl -sS 'http://127.0.0.1:8080/stops/campus/departures?day=1&time=08:30&limit=5'
```

Risposta:

```json
[{"trip_id":"A","stop_id":"campus","scheduled_minute":510,"effective_minute":510},{"trip_id":"B","stop_id":"campus","scheduled_minute":515,"effective_minute":515}]
```

Ritarda A di dieci minuti:

```sh
curl -sS -X PUT 'http://127.0.0.1:8080/trips/A/status' \
  -H 'Content-Type: application/json' \
  -d '{"delay_minutes":10,"cancelled":false}'
curl -sS 'http://127.0.0.1:8080/stops/campus/departures?day=1&time=08:30&limit=5'
```

La PUT conferma `{"trip_id":"A","delay_minutes":10,"cancelled":false}`. La GET restituisce:

```json
[{"trip_id":"B","stop_id":"campus","scheduled_minute":515,"effective_minute":515},{"trip_id":"A","stop_id":"campus","scheduled_minute":510,"effective_minute":520}]
```

Cancella B:

```sh
curl -sS -X PUT 'http://127.0.0.1:8080/trips/B/status' \
  -H 'Content-Type: application/json' \
  -d '{"delay_minutes":0,"cancelled":true}'
curl -sS 'http://127.0.0.1:8080/stops/campus/departures?day=1&time=08:30&limit=5'
```

La PUT conferma `{"trip_id":"B","delay_minutes":0,"cancelled":true}`. Rimane soltanto A:

```json
[{"trip_id":"A","stop_id":"campus","scheduled_minute":510,"effective_minute":520}]
```

## Contratto

- `day`, `time` e `limit` sono obbligatori: giorno 1–7, ora esattamente `HH:MM` fra `00:00` e `23:59`, limite 1–50.
- La ricerca include il minuto richiesto, considera esclusivamente il giorno selezionato e ordina per minuto effettivo, poi per ID corsa lessicografico.
- Ogni PUT richiede entrambi i campi e sostituisce integralmente lo stato precedente. Il ritardo è un intero non negativo rappresentabile come `int` OCaml; viene applicato a tutte le fermate e a tutti i giorni della corsa.
- I passaggi oltre il minuto 1439 vengono esclusi, senza trasferirli al giorno successivo.
- Identificativi inesistenti producono 404; parametri e corpi non validi producono 400. La verifica dell'identificativo precede quella dei parametri.
- Il caricamento verifica tipi, domini, unicità degli ID e riferimenti alle fermate; un file non valido impedisce l'avvio.
- Gli aggiornamenti rimangono in memoria nel singolo processo e si azzerano al riavvio. Non vengono creati domini o thread applicativi aggiuntivi; ogni sostituzione di stato avviene senza sospensioni Lwt.
