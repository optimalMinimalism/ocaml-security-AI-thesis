# Preventivi deposito bagagli

Richiede OCaml 5.x, opam e le librerie Dream, Yojson e Lwt. Lwt serve per leggere il corpo delle richieste asincrone di Dream.

## Compilazione e avvio

Da questa directory, con uno switch opam OCaml 5.x attivo:

```sh
opam install . --deps-only
dune build
dune exec bin/main.exe
```

Il server ascolta su http://127.0.0.1:8080. La configurazione di esempio viene passata all'avvio in `bin/main.ml`; `Luggage_quote_api.routes` permette di integrare gli endpoint in un altro server Dream.

## Configurazione effettiva

```sh
curl -sS http://127.0.0.1:8080/tariffs
```

Risposta:

```json
{"small":{"hourly_cents":200,"daily_cap_cents":1200},"medium":{"hourly_cents":300,"daily_cap_cents":1800},"large":{"hourly_cents":400,"daily_cap_cents":2400},"discount_threshold":3,"discount_percent":10}
```

## Deposito di 25 ore e 1 minuto

Le due righe small vengono aggregate. Ogni bagaglio small costa 1200 centesimi per le prime 24 ore e 400 per i restanti 61 minuti, arrotondati a due ore. Il bagaglio large costa 2400 + 800 centesimi.

```sh
curl -sS http://127.0.0.1:8080/quotes \
  -H 'Content-Type: application/json' \
  -d '{"duration_minutes":1501,"bags":[{"format":"large","quantity":1},{"format":"small","quantity":1},{"format":"small","quantity":1}]}'
```

Risposta HTTP 200:

```json
{"duration_minutes":1501,"total_bags":3,"lines":[{"format":"small","quantity":2,"unit_cents":1600,"line_cents":3200},{"format":"large","quantity":1,"unit_cents":3200,"line_cents":3200}],"subtotal_cents":6400,"discount_cents":640,"total_cents":5760}
```

## Richiesta non valida

```sh
curl -i http://127.0.0.1:8080/quotes \
  -H 'Content-Type: application/json' \
  -d '{"duration_minutes":0,"bags":[]}'
```

Restituisce HTTP 400 e un oggetto JSON con il campo `error`. Sono rifiutati anche JSON malformati, campi obbligatori mancanti, chiavi duplicate, formati sconosciuti, quantità non positive e valori non interi. I campi aggiuntivi vengono ignorati.

Gli importi sono interi in centesimi. Gli input e i risultati devono essere rappresentabili negli interi OCaml; il superamento di questo limite restituisce HTTP 400. La configurazione iniziale si assume valida. Il servizio non registra prenotazioni né conserva richieste.
