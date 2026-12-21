# API mensa

Richiede OCaml 5.x, dune 3.x, Dream e Yojson. Con opam:

```sh
opam install dune dream yojson
dune build
dune exec ./server.exe
```

In un altro terminale:

```sh
curl 'http://127.0.0.1:8080/menus?date=2026-12-21&vegetarian=true&offset=0&limit=20'
curl 'http://127.0.0.1:8080/menus/2026-12-21/summary'
```

Le categorie sono confrontate esattamente, rispettando maiuscole e minuscole. I parametri sconosciuti o ripetuti sono considerati non validi. Il catalogo iniziale deve avere ID univoci, date valide, categorie non vuote e prezzi non negativi; un catalogo non valido causa `Invalid_argument` all'avvio.
