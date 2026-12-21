# Botanical_sexp

Richiede OCaml 5.x, dune 3.x e Sexplib. Installare le dipendenze con `opam install . --deps-only`, quindi eseguire l'esempio con `dune exec ./example.exe`.

`Botanical_sexp.of_string` decodifica una singola S-expression; gli errori contengono un percorso strutturale, con indici delle liste a partire da zero. `Botanical_sexp.to_string` serializza un albero e rifiuta mesi fuori dall'intervallo 1–12.
