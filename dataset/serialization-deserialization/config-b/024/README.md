# Formula_json

Richiede OCaml 5.x, Dune >= 3.0 e Yojson. Il modulo usa esclusivamente Yojson.Basic e la libreria standard.

```sh
opam install 'ocaml>=5.0.0' 'dune>=3.0' yojson
dune exec ./main.exe
```

`main.ml` deserializza una chiamata SUM contenente un'operazione binaria, quindi serializza sia l'albero ottenuto sia un albero costruito direttamente.

API: `decode : string -> (expr, error) result` e `encode : expr -> (string, error) result`. Gli errori contengono `path` e `message`. I campi aggiuntivi vengono ignorati; in presenza di chiavi duplicate viene usata la prima occorrenza. I nomi e gli indirizzi vengono validati e convertiti in maiuscolo in entrambe le direzioni. I numeri sono convertiti in float finiti, con la normale precisione floating-point di OCaml.
