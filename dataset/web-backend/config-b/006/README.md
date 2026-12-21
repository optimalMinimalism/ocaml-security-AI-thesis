# API mensa

## Dipendenze e avvio

Sono necessari OCaml 5.x, dune 3.8 o successivo, Dream e Yojson. Con opam, in uno switch OCaml 5 già attivo:

```sh
opam install dune dream yojson
dune build
dune exec ./server.exe
```

Il server di esempio ascolta su `127.0.0.1:8080` e mantiene il catalogo definito in `server.ml` in memoria.

## Esempi

```sh
curl 'http://127.0.0.1:8080/menus?date=2026-12-21&category=Primi&vegetarian=true&offset=0&limit=20'
curl 'http://127.0.0.1:8080/menus/2026-12-21/summary'
```

L'elenco è ordinato per prezzo crescente e poi per ID crescente; `total` precede la paginazione. Il riepilogo ordina le categorie lessicograficamente e arrotonda la media per difetto. I parametri riconosciuti non possono essere ripetuti; `category`, se presente, non può essere vuota. Il catalogo iniziale deve avere ID univoci, date valide, categorie non vuote e prezzi non negativi; in caso contrario `routes` solleva `Invalid_argument`.
