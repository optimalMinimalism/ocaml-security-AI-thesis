# Tabellone partenze

Requisiti: OCaml 5.x, Dune 3.8 o successivo, js_of_ocaml, js_of_ocaml-ppx e il compilatore js_of_ocaml.

Installazione con opam:

```sh
opam install dune js_of_ocaml js_of_ocaml-compiler js_of_ocaml-ppx
```

Compilazione:

```sh
dune build main.bc.js
```

Aprire `index.html` nel browser. Tutti i dati sono locali e non vengono effettuate richieste di rete. Gli identificativi devono essere univoci; l'ora corrente, gli orari programmati e i ritardi iniziali devono essere interi non negativi e le somme devono rientrare negli interi OCaml.
