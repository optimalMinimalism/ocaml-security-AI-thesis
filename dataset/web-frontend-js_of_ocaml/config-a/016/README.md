# Editor sottotitoli

Richiede OCaml 5.x, opam, Dune 3.8 o successivo, js_of_ocaml, js_of_ocaml-lwt, lwt e yojson.

```sh
opam install dune js_of_ocaml js_of_ocaml-compiler js_of_ocaml-lwt lwt yojson
dune build main.bc.js
python3 -m http.server 8000
```

Aprire http://localhost:8000/ nel browser. La pagina inizializza tre sottotitoli su una durata di 15 secondi; i primi due si sovrappongono. Modificare i campi e uscire dal campo per confermare. Selezionare le righe con le caselle per eliminarle o spostarle insieme. Il pulsante di esportazione scarica l'elenco corrente in JSON.
