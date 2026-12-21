# Segnapunti

Servono OCaml 5.x, Dune 3.8 o successivo, js_of_ocaml e js_of_ocaml-ppx. Con opam:

```sh
opam install dune js_of_ocaml js_of_ocaml-ppx
dune build main.bc.js
```

Aprire `index.html` nel browser. Il punto di ingresso monta `Segnapunti` nell'elemento con ID `segnapunti`; per integrarlo altrove chiamare `Segnapunti.mount` passando un elemento DOM.

Esempio: inserire i nomi e premere **Avvia**. Portare il primo set a 24–24 con i pulsanti dei punti. Assegnare un punto a ciascuna squadra: il punteggio è 25–25 e il set continua. Assegnare due punti alla squadra A: il set termina 27–25 e il successivo inizia 0–0. Premere **Annulla ultimo punto**: il primo set torna corrente sul 26–25 e il set vinto viene rimosso. L'annullamento è ripetibile; **Azzera** cancella la cronologia e rende nuovamente modificabili i nomi.
