# Scaffale personale

È necessario OCaml 5.x con opam. Installare Dune, js_of_ocaml e il preprocessore PPX:

```sh
opam install dune js_of_ocaml js_of_ocaml-ppx
```

Compilare e avviare un server statico dalla radice del progetto:

```sh
dune build main.bc.js
python3 -m http.server 8000
```

Aprire `http://localhost:8000/`. Le modifiche restano in memoria fino al ricaricamento della pagina. `Scaffale.mount` valida i dati iniziali e solleva `Invalid_argument` per identificatori duplicati o pagine fuori intervallo.
