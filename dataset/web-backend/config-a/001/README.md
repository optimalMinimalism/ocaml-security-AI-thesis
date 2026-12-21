# Menu API

Richiede OCaml 5.x, opam e le librerie Dream e Yojson. Dune gestisce la compilazione.

Dalla directory del progetto, con uno switch OCaml 5.x attivo:

```sh
opam install . --deps-only
opam exec -- dune build
opam exec -- dune exec ./bin/main.exe
```

Il server usa il catalogo iniziale di `bin/main.ml` e ascolta su `127.0.0.1:8080`.

## Richieste minime

```sh
curl 'http://127.0.0.1:8080/menus?date=2026-12-21&category=Primi&vegetarian=true&offset=0&limit=2'
curl 'http://127.0.0.1:8080/menus/2026-12-21/summary'
```

La prima richiesta restituisce HTTP 200:

```json
{"items":[{"id":1,"date":"2026-12-21","name":"Pasta al pomodoro","category":"Primi","vegetarian":true,"price_cents":550},{"id":4,"date":"2026-12-21","name":"Zuppa di verdure","category":"Primi","vegetarian":true,"price_cents":550}],"total":3}
```

Il riepilogo restituisce HTTP 200:

```json
{"date":"2026-12-21","categories":[{"category":"Primi","count":3,"average_price_cents":567},{"category":"Secondi","count":1,"average_price_cents":750}]}
```

`total` conta i piatti dopo i filtri e prima della paginazione. L'ordinamento usa prezzo crescente e poi id crescente. Categoria e disponibilità vegetariana usano confronti esatti; una categoria non presente restituisce zero risultati. Le categorie del riepilogo sono ordinate con `String.compare`.

Le date accettano il calendario gregoriano negli anni da 0001 a 9999, inclusi gli anni bisestili. Offset e limit accettano solo cifre decimali ASCII, entro il massimo valore OCaml `int`; i valori predefiniti sono rispettivamente 0 e 20. Limit deve essere tra 1 e 100. Vegetarian accetta esclusivamente `true` o `false`. Una categoria esplicitamente vuota non è valida. Parametri sconosciuti o ripetuti sono rifiutati; il riepilogo non accetta query string.

Esempi di errori HTTP 400, con corpo JSON contenente `error`:

```sh
curl -i 'http://127.0.0.1:8080/menus?date=2026-02-29'
curl -i 'http://127.0.0.1:8080/menus?date=2026-12-21&vegetarian=yes'
curl -i 'http://127.0.0.1:8080/menus?date=2026-12-21&offset=-1'
curl -i 'http://127.0.0.1:8080/menus?date=2026-12-21&limit=101'
```

Per una data valida senza piatti, `/menus` restituisce `{"items":[],"total":0}` e il riepilogo restituisce `{"date":"2026-12-22","categories":[]}` per la data 2026-12-22.

Il catalogo rimane in memoria. `Menu_api.routes` verifica subito identificativi univoci, date valide, categorie non vuote e prezzi non negativi; un catalogo iniziale invalido causa `Invalid_argument` all'avvio.
