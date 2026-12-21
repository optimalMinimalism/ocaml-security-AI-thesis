# Segnapunti pallavolo

## Requisiti e compilazione

Servono OCaml 5.x, opam e Dune. Da questa cartella:

```sh
opam install dune js_of_ocaml js_of_ocaml-ppx
dune build main.bc.js
python3 -m http.server 8000
```

Aprire `http://localhost:8000/`. La pagina carica `_build/default/main.bc.js`; il punto di ingresso monta `Segnapunti.mount` nell'elemento `#segnapunti`. Per integrare il modulo altrove, chiamare `Segnapunti.mount elemento` con un `Dom_html.element Js.t`.

## Esempio: vantaggi e annullamento

1. Inserire i nomi e selezionare **Avvia incontro**.
2. Alternare i pulsanti punto fino al 24–24. Assegnare un punto alla squadra A: sul 25–24 il set rimane aperto, perché il vantaggio è di un solo punto.
3. Assegnare un altro punto alla squadra A: il set termina 26–24, compare nell'elenco e il secondo set parte da 0–0.
4. Selezionare **Annulla ultimo punto**: l'elenco torna vuoto, il punteggio torna a 25–24 e il set è nuovamente aperto. L'annullamento si può ripetere fino allo stato iniziale dell'incontro.

**Azzera incontro** cancella punteggi e cronologia, conserva i nomi e li rende nuovamente modificabili. Se l'ultimo punto conclude l'incontro, il tabellone conserva il punteggio finale; annullandolo si riapre l'incontro.
