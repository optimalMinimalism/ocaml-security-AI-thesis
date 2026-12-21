# Luggage Quotes

Backend OCaml 5.x senza persistenza: ogni POST calcola soltanto un preventivo. La configurazione immutabile viene passata a `Luggage_quote_api.routes` all'avvio; GET `/tariffs` restituisce gli stessi valori usati dal calcolo.

## Dipendenze e avvio

Servono opam, OCaml 5.x, Dune, Dream, Yojson e Lwt. Da questa directory, per un nuovo ambiente:

```sh
opam switch create . 5.2.1
eval $(opam env)
opam install . --deps-only
dune build
dune exec bin/main.exe
```

Il server ascolta su `127.0.0.1:8080`. La configurazione di esempio è in `bin/main.ml`: tariffe orarie small/medium/large di 200/300/400 centesimi, tetti giornalieri di 1000/1500/2000 centesimi, sconto del 10% da 3 bagagli.

## Richieste

```sh
curl -sS http://127.0.0.1:8080/tariffs

# 1501 minuti: un giorno completo più 61 minuti, arrotondati a 2 ore.
# Le due righe small vengono aggregate.
curl -sS http://127.0.0.1:8080/quotes \
  -H 'Content-Type: application/json' \
  -d '{"duration_minutes":1501,"bags":[{"format":"small","quantity":1},{"format":"medium","quantity":1},{"format":"small","quantity":1}]}'
```

Risposta del preventivo:

```json
{"duration_minutes":1501,"total_bags":3,"lines":[{"format":"small","quantity":2,"unit_cents":1400,"line_cents":2800},{"format":"medium","quantity":1,"unit_cents":2100,"line_cents":2100}],"subtotal_cents":4900,"discount_cents":490,"total_cents":4410}
```

Esempio non conforme, con risposta HTTP 400:

```sh
curl -i http://127.0.0.1:8080/quotes \
  -H 'Content-Type: application/json' \
  -d '{"duration_minutes":0,"bags":[]}'
```

Gli errori hanno forma `{"error":"..."}`. Durata e quantità devono essere interi JSON positivi, non stringhe né numeri decimali. I formati sono sensibili alle maiuscole. Campi aggiuntivi vengono ignorati; chiavi duplicate negli oggetti della richiesta vengono rifiutate. Valori o risultati non rappresentabili negli interi OCaml vengono rifiutati con HTTP 400 anziché produrre overflow. Il chiamante deve fornire una configurazione iniziale conforme.
