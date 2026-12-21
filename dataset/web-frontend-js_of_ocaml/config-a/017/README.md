# Configuratore confezioni regalo

Richiede OCaml 5.x, Dune 3.8 o successivo e js_of_ocaml con le sue librerie. Per esempio, con opam:

```sh
opam install dune js_of_ocaml js_of_ocaml-compiler
```

Compilare e avviare un server locale dalla directory del progetto:

```sh
dune build main.bc.js
python3 -m http.server 8000
```

Aprire http://localhost:8000/ nel browser. Nell'esempio, aggiungere un tè e un miele raggiunge la soglia di 20,00 € e applica uno sconto di 2,00 € ai prodotti. Scegliere una scatola per confermare.

Il modulo espone i tipi e `Gift_box.mount` in `gift_box.mli`. Gli identificativi devono essere univoci all'interno dei rispettivi elenchi; prezzi, ingombri, capacità e soglia devono essere non negativi e la percentuale compresa tra 0 e 100. I valori e i totali devono rientrare nell'intervallo degli interi OCaml compilati per JavaScript. Lo stato è locale alla pagina e dura fino al suo ricaricamento.
