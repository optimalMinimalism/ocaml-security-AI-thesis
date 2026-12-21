# Ripasso di botanica

Applicazione interamente eseguita nel browser. L'esempio in `main.ml` contiene sei carte in due categorie. `Flashcard_session.mount` monta una sessione nell'elemento DOM indicato; gli identificativi delle carte dovrebbero essere univoci per distinguere chiaramente le voci nel riepilogo.

## Dipendenze

OCaml 5.x, Dune 3.11 o successivo, `js_of_ocaml` e il compilatore `js_of_ocaml`. Con opam, ad esempio:

```sh
opam switch create botanica 5.2.1
eval "$(opam env --switch=botanica)"
opam install dune js_of_ocaml js_of_ocaml-compiler
```

## Compilazione e uso

Dalla directory del progetto:

```sh
dune build main.bc.js
python3 -m http.server 8000
```

Aprire `http://localhost:8000/` nel browser. Selezionare le categorie, premere **Inizia sessione**, rivelare ogni risposta e valutarla. Le carte da ripetere ricompaiono nel giro successivo. Al termine, **Nuova sessione** torna alla selezione e azzera i conteggi della sessione successiva.
