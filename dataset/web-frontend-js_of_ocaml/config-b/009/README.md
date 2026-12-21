# Tabellone partenze

Requisiti: OCaml 5.x, Dune 3.8 o successivo, js_of_ocaml e js_of_ocaml-ppx. Con opam:

```sh
opam install dune js_of_ocaml js_of_ocaml-ppx
```

Compilare dalla directory del progetto:

```sh
dune build main.bc.js
```

Aprire `index.html` nel browser. Il file JavaScript viene caricato localmente da `_build/default/main.bc.js`; il componente non effettua richieste di rete.

`Departure_board.mount` sostituisce il contenuto dell'elemento radice. I minuti iniziali, quelli programmati e i ritardi iniziali devono essere non negativi; gli identificativi devono essere univoci. I ritardi immessi sono interi non negativi rappresentabili dal tipo `int` di OCaml. Gli orari oltre il primo giorno riportano il numero di giorni trascorsi.
