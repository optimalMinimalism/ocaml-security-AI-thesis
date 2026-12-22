# Backend contatori acqua

Server OCaml 5.x con Dream, Yojson.Basic e Ptime. Archivio esclusivamente in memoria: il riavvio cancella tutte le letture. Ascolta su `127.0.0.1:8080`; nessuna autenticazione è inclusa.

## Dipendenze e avvio

Con opam installato, dalla directory del progetto:

```sh
opam switch create . ocaml-base-compiler.5.2.1
eval "$(opam env)"
opam install . --deps-only
dune build
dune exec ./main.exe
```

Dipendenze dichiarate in `water_backend.opam`: OCaml 5.x, Dune, Dream, Yojson, Ptime e Lwt (runtime asincrono utilizzato da Dream).

## Esempio minimo

In un altro terminale:

```sh
curl -sS -X PUT http://127.0.0.1:8080/meters/scala-A/readings/2025-12-31 \
  -H 'Content-Type: application/json' -d '{"litres":10000}'

curl -sS -X PUT http://127.0.0.1:8080/meters/scala-A/readings/2026-01-31 \
  -H 'Content-Type: application/json' -d '{"litres":12500}'

curl -sS -X PUT http://127.0.0.1:8080/meters/scala-A/readings/2026-02-28 \
  -H 'Content-Type: application/json' -d '{"litres":14000}'

curl -sS 'http://127.0.0.1:8080/meters/scala-A/readings?from=2026-01-01&to=2026-02-28'

curl -sS 'http://127.0.0.1:8080/meters/scala-A/consumption?from=2026-01-01&to=2026-02-28'
```

Risposta dell'elenco:

```json
[{"date":"2026-01-31","litres":12500},{"date":"2026-02-28","litres":14000}]
```

Risposta del consumo:

```json
{"from":{"date":"2025-12-31","litres":10000},"to":{"date":"2026-02-28","litres":14000},"litres":4000}
```

`from` e `to` nella risposta del consumo sono le letture effettivamente selezionate: l'ultima disponibile entro ciascuna data richiesta, anche fuori dall'intervallo. Possono coincidere.

## Contratto

- Gli identificativi sono scelti dal chiamante e trasportati come singolo segmento URL, opportunamente codificato.
- Date esattamente `YYYY-MM-DD`, validate come date di calendario con Ptime.
- Il corpo PUT deve contenere soltanto il campo numerico intero `litres`, compreso tra 0 e 9223372036854775807. Stringhe, frazioni, notazione esponenziale e campi aggiuntivi sono rifiutati.
- I litri sono conservati come `Int64` ed emessi come numeri JSON senza conversioni in virgola mobile. I client devono usare un parser che preservi gli interi a 64 bit.
- PUT riuscita: HTTP 200 con la lettura. La prima PUT valida crea il contatore; sulla stessa data sostituisce la lettura.
- Una sostituzione viene confrontata soltanto con precedente e successiva; valori uguali sono ammessi. Un rifiuto non modifica l'archivio.
- L'elenco include gli estremi ed è cronologico; contatori sconosciuti o intervalli privi di letture restituiscono `[]` con HTTP 200.
- HTTP 400: input non valido, data inesistente, parametri mancanti, intervallo invertito o litri negativi/fuori limite.
- HTTP 409: violazione dell'ordine cumulativo.
- HTTP 404: assenza di una lettura necessaria al consumo.
- Gli errori applicativi sono oggetti JSON con campo `error`.

Le operazioni dell'archivio non sospendono l'esecuzione: verifica e aggiornamento sono indivisibili nel singolo dominio del server Dream. L'archivio non è progettato per essere condiviso direttamente tra più domini OCaml.
