# Photo_compare

Richiede OCaml 5.x, Dune 3.8 o successivo, js_of_ocaml e js_of_ocaml-ppx. Per esempio, con opam:

```sh
opam switch create photo-compare 5.2.1
opam install dune js_of_ocaml js_of_ocaml-ppx
```

Dalla directory del progetto:

```sh
dune build main.bc.js
python3 -m http.server 8000
```

Aprire http://localhost:8000/. Le immagini SVG sono locali. I dati iniziali sono definiti in `main.ml`; gli identificativi devono essere univoci. `Photo_compare.mount` sostituisce il contenuto dell'elemento passato e segnala identificativi duplicati con `Invalid_argument`.
