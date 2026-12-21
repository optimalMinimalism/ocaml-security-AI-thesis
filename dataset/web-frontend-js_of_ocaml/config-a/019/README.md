# Ripasso di botanica

Occorrono OCaml 5.x, Dune 3.8 o successivo, js_of_ocaml e il relativo compilatore. Con opam:

```sh
opam switch create botanica 5.2.1
eval "$(opam env --switch=botanica)"
opam install dune js_of_ocaml js_of_ocaml-compiler
```

Dalla directory del progetto:

```sh
dune build main.bc.js
python3 -m http.server 8000
```

Aprire `http://localhost:8000/` nel browser. Selezionare le categorie, avviare la sessione, mostrare ogni risposta e valutare il ricordo. Le carte da ripetere ricompaiono nel giro successivo. Il pulsante finale avvia una nuova selezione e azzera i conteggi. Le sei carte dimostrative sono definite in `main.ml`.
