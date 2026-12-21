# Recipe scaler

Dipendenze: OCaml 5.x, Dune 3.8 o successivo, js_of_ocaml e js_of_ocaml-ppx.

Con opam:

```sh
opam install dune js_of_ocaml js_of_ocaml-ppx
dune build main.bc.js
```

Aprire `index.html` nel browser. Tutti i file necessari sono locali; non è richiesto un servizio remoto. La ricetta dimostrativa è definita in `main.ml`.
