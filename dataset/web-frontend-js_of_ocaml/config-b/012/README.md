# Mosaico

Dipendenze: OCaml 5.x, Dune 3.11 o successivo, js_of_ocaml, js_of_ocaml-ppx e yojson. Con opam:

```sh
opam install dune js_of_ocaml js_of_ocaml-ppx yojson
dune build main.bc.js
python3 -m http.server 8000
```

Aprire http://localhost:8000/. La tavolozza di esempio è definita in `main.ml`. Per integrare il componente, chiamare `Mosaico.mount` con un elemento DOM e un array di otto stringhe colore CSS distinte. Gli indici esportati sono da 0 a 7; ogni riga di `cells` contiene 16 indici. Le stringhe devono essere colori CSS validi: il modulo controlla numero e unicità delle stringhe, non la validità CSS.
