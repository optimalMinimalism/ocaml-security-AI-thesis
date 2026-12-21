# Recipe JSON

Richiede OCaml 5.x, dune e yojson. Dalla directory del progetto, in uno switch opam con OCaml 5.x:

```sh
opam install . --deps-only
opam exec -- dune build
opam exec -- dune exec ./example.exe
```

L'esempio serializza e rilegge una ricetta con quantità numerica e testuale, alternative ordinate, nota assente e nota vuota. Verifica inoltre che la ricetta riletta coincida con l'originale.

Per importare da file:

```ocaml
let import_file filename =
  Recipe_json.of_json (Yojson.Safe.from_file filename)
```

Gli errori strutturali restituiscono `Error { path; description }`; ad esempio un valore numerico errato nel primo ingrediente ha percorso `$.ingredients[0].quantity.value`. Gli errori di sintassi JSON e di accesso al file sono gestiti dal chiamante tramite le eccezioni del parser e della libreria standard.

L'ordine dei campi esportati è `name`, `servings`, `ingredients`, `steps`; per gli ingredienti è `name`, `quantity`, `alternatives`, seguito da `note` se presente. Le liste conservano il proprio ordine. `note: null` viene rifiutato: solo un campo assente rappresenta `None`.

Le quantità numeriche usano `float`: gli interi JSON sono accettati e convertiti, con possibile arrotondamento per valori molto grandi. NaN e infinito sono rifiutati. Le porzioni devono essere interi rappresentabili dal tipo OCaml `int`.
