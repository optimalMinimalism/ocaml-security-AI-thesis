# Photo_compare

Componente DOM in OCaml 5.x con js_of_ocaml, senza framework JavaScript.

## Dipendenze e compilazione

Sono necessari opam, OCaml 5.x, Dune >= 3.11, js_of_ocaml e js_of_ocaml-ppx. Python 3 serve soltanto per il server statico dell'esempio.

Per creare un ambiente locale, dalla directory del progetto:

```sh
opam switch create . ocaml-base-compiler.5.2.1
eval $(opam env)
opam install 'dune>=3.11' js_of_ocaml js_of_ocaml-ppx
dune build main.bc.js
python3 -m http.server 8000
```

Aprire http://localhost:8000/index.html. Il file HTML carica `_build/default/main.bc.js`; le quattro immagini SVG sono locali. Nell'esempio ciascuna immagine viene usata sia come miniatura sia come immagine completa.

## Uso

Il programma completo è in `main.ml`: costruisce una lista di quattro record `Photo_compare.photo`, trova il contenitore DOM e chiama:

```ocaml
Photo_compare.mount root photos
```

Il contenitore viene svuotato al montaggio. Ogni montaggio mantiene uno stato indipendente. Album e ricerca nel titolo si combinano; la ricerca usa `String.lowercase_ascii`, senza modificare spazi o caratteri non ASCII. Il cambio dei filtri mantiene entrambe le selezioni.

Le nuove fotografie occupano prima sinistra, poi destra. Se entrambe sono occupate, compare un messaggio senza modificare il confronto. Una fotografia già presente non viene duplicata. Rimuovere una fotografia libera soltanto la sua posizione; lo scambio è disponibile quando entrambe sono occupate. Gli identificativi duplicati nella lista iniziale vengono normalizzati conservando la prima fotografia.

Per una verifica manuale: selezionare due fotografie, cambiare entrambi i filtri e controllare che il confronto resti visibile; selezionare una terza fotografia e verificare il messaggio; rimuovere la sinistra e selezionare una nuova fotografia; scambiare le posizioni. Cercare `ALBA` verifica la ricerca ASCII senza distinzione di maiuscole; cercare un titolo inesistente mostra lo stato vuoto.
