# Scheda annaffiature

Richiede OCaml 5.x, Dune 3.8 o successivo, `js_of_ocaml` e `js_of_ocaml-ppx`. Con opam:

```sh
opam install dune js_of_ocaml js_of_ocaml-ppx
dune build main.bc.js
```

Aprire `index.html` nel browser. Il file carica `_build/default/main.bc.js`. L'esempio fissa la data corrente al 21 dicembre 2026: la Monstera è in ritardo, il Basilico scade oggi e la Sansevieria scade più avanti. Lo stato rimane soltanto in memoria fino alla chiusura o al ricaricamento della pagina.

Per integrare il modulo, creare le piante e chiamare `Watering_board.mount elemento ~today piante`. Le date possono essere costruite con `date_of_string` nel formato `YYYY-MM-DD`. Gli identificativi devono essere univoci e gli intervalli positivi. Il filtro «Da annaffiare oggi» mostra le sole scadenze odierne; «In ritardo» mostra quelle precedenti.
