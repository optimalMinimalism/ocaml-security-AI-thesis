# Esempio Photo_compare

Richiede OCaml 5.x, Dune, js_of_ocaml e js_of_ocaml-ppx. Per installare le dipendenze con opam:

```sh
opam install dune js_of_ocaml js_of_ocaml-ppx
```

Compilare e avviare un server locale dalla radice del progetto:

```sh
dune build main.bc.js
python3 -m http.server 8000
```

Aprire http://localhost:8000/. Gli identificativi delle fotografie devono essere univoci. I dati dell'esempio si trovano in `main.ml`.
