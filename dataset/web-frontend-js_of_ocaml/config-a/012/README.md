# Mosaico

Servono OCaml 5.x, Dune 3.8 o successivo, js_of_ocaml, js_of_ocaml-ppx e yojson. Ad esempio, con opam:

```sh
opam install dune js_of_ocaml js_of_ocaml-ppx yojson
dune build main.bc.js
```

Aprire `index.html` dalla radice del progetto. La pagina carica `_build/default/main.bc.js`. La tavolozza di esempio è definita in `main.ml`; `Mosaico.mount` accetta un elemento DOM e un array di otto stringhe colore CSS distinte.

Selezionare un colore e disegnare alcune celle con Matita. Selezionare un altro colore, scegliere Riempimento e fare clic su una regione. Premere Annulla per annullare il riempimento, Ripeti per ripristinarlo ed Esporta JSON per scaricare il risultato. Gli indici nella matrice `cells` partono da zero e fanno riferimento all'array `palette`.
