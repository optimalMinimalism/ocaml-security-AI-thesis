Richiede OCaml 5.x, Dune, js_of_ocaml, js_of_ocaml-ppx e il compilatore js_of_ocaml. Con opam:

```sh
opam install dune js_of_ocaml js_of_ocaml-ppx
 dune build main.bc.js
```

Aprire `index.html` nel browser. Tutti i dati e lo stato rimangono in memoria nella pagina.
