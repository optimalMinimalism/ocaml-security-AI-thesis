# Scheda annaffiature

Requisiti: OCaml 5.x, Dune 3.8 o successivo, js_of_ocaml e js_of_ocaml-ppx. Con opam:

```sh
opam install dune js_of_ocaml js_of_ocaml-ppx
```

Compilare dalla cartella del progetto:

```sh
dune build main.bc.js
```

Aprire `index.html` nel browser. L'esempio usa come data corrente il 21 dicembre 2026; Monstera è in ritardo. Per integrare il componente, chiamare `Watering_board.mount` passando un elemento DOM, la data corrente e la lista delle piante. Date non valide, intervalli non positivi o superiori a 3.650.000 giorni e identificativi duplicati provocano `Invalid_argument`.
