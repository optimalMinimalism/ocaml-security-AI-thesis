# Restaurant board

Richiede OCaml 5.x, dune 3.8 o successivo, js_of_ocaml e js_of_ocaml-compiler. Per esempio con opam:

```sh
opam install dune js_of_ocaml js_of_ocaml-compiler
dune build main.bc.js
```

Aprire `index.html` nel browser. Tutto lo stato è locale alla pagina e si perde ricaricandola.

Esempio: selezionare Tavolo 1, aprire con due coperti, aggiungere due unità di pasta e inviare. Aggiungere una pizza e inviare una seconda volta. In cucina avanzare la pasta fino a Pronta; in sala servirne una sola unità, verificando che ne resti una. Servire la seconda, preparare e servire la pizza. Avviare il conto, creare un secondo conto e spostarvi una o più unità. Pagare entrambi i conti e chiudere la visita.

Nelle righe della bozza premere Aggiorna dopo aver modificato quantità o nota, prima di altre azioni.
