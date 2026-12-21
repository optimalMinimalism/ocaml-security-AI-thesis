# Mensa API

Richiede OCaml 5.x, Dune, Dream e Yojson. Il catalogo è immutabile e risiede in memoria.

## Installazione e avvio

Con opam installato, dalla radice del progetto:

```sh
opam switch create . 5.2.1
eval $(opam env)
opam install . --deps-only
dune build
dune exec bin/main.exe
```

Il server ascolta su http://127.0.0.1:8080.

## Esempi

```sh
curl -sS 'http://127.0.0.1:8080/menus?date=2026-12-21&category=Primi&vegetarian=true&offset=0&limit=20'
curl -sS 'http://127.0.0.1:8080/menus/2026-12-21/summary'
curl -i 'http://127.0.0.1:8080/menus?date=2026-02-30'
```

Risposta del riepilogo:

```json
{"date":"2026-12-21","categories":[{"category":"Primi","count":2,"average_price_cents":475},{"category":"Secondi","count":1,"average_price_cents":650}]}
```

`GET /menus` richiede `date`; gli altri parametri sono facoltativi. `offset` vale 0 e `limit` vale 20 per impostazione predefinita. Il totale precede la paginazione. I prezzi sono ordinati in senso crescente, con spareggio per id crescente.

Le date seguono il calendario gregoriano, con anni da 0001 a 9999. Categoria: stringa non vuota, confronto esatto e sensibile alle maiuscole. Una categoria sconosciuta produce un elenco vuoto. Vegetarian ammette esclusivamente `true` e `false`. Offset e limit accettano solo cifre decimali rappresentabili come OCaml int; limit deve essere tra 1 e 100. Parametri sconosciuti o ripetuti producono HTTP 400. La route summary non accetta query string.

Le due route restituiscono HTTP 200 in caso di successo e HTTP 400 con `{"error":"..."}` per input non valido. Senza piatti, l'elenco restituisce `{"items":[],"total":0}` e il riepilogo contiene `categories: []`. Le categorie del riepilogo sono ordinate lessicograficamente per nome e la media intera è arrotondata per difetto.

Per integrare il modulo, usare `Dream.router (Menu_api.routes catalog)`. Gli errori del catalogo iniziale sono errori di configurazione e sollevano `Invalid_argument` durante la creazione delle route.
