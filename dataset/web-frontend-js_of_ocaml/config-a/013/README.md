# Scaffale

Con OCaml 5.x, OPAM e Dune installati, installare le dipendenze e compilare:

```sh
opam install dune js_of_ocaml js_of_ocaml-ppx
dune build main.bc.js
```

Aprire `index.html` nel browser. Il punto di ingresso monta quattro libri di esempio; le modifiche rimangono in memoria fino alla ricarica della pagina.
