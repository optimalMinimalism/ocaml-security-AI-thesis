# Segnapunti OCaml

## Dipendenze e compilazione

Servono opam, OCaml 5.x, Dune, js_of_ocaml e js_of_ocaml-ppx. Da questa directory, in una shell con opam inizializzato:

```sh
opam switch create . ocaml-base-compiler.5.2.1
eval $(opam env)
opam install . --deps-only
dune build src/main.bc.js
python3 -m http.server 8000
```

Aprire http://localhost:8000/index.html. Python serve soltanto i file statici; tutto lo stato risiede nel browser. Ricaricando la pagina si perde l'incontro.

## Integrazione

L'interfaccia pubblica è:

```ocaml
open Js_of_ocaml

let monta contenitore =
  Segnapunti.mount contenitore
```

Il contenitore ha tipo `Dom_html.element Js.t`. Chiamare `mount` quando il DOM è disponibile, come in `src/main.ml`. Ogni montaggio mantiene stato e cronologia indipendenti; il contenuto precedente del contenitore viene sostituito. I nomi sono inseriti come testo DOM, non come HTML.

## Esempio: vantaggi e annullamento

1. Impostare `Aurora` e `Boreale`, quindi premere **Avvia incontro**.
2. Alternare un punto per squadra per 24 volte: il primo set è sul **24–24**.
3. Assegnare un punto ad Aurora: **25–24**, set ancora aperto.
4. Assegnare un altro punto ad Aurora: il primo set termina **26–24**. Aurora conduce **1–0** nei set e il secondo set parte automaticamente da **0–0**.
5. Premere **Annulla ultimo punto**: scompare il set concluso e si torna al primo set sul **25–24**, con **0–0** nei set vinti.
6. Premere nuovamente annulla: si torna sul **24–24**. Si può proseguire fino allo stato immediatamente successivo all'avvio.

I primi quattro set richiedono almeno 25 punti e due punti di vantaggio; il quinto almeno 15 e due di vantaggio, senza limite massimo. Alla terza vittoria di set appare il vincitore e i pulsanti punto vengono disabilitati. Annullare il punto decisivo riapre anche un incontro terminato. **Azzera incontro** conserva i nomi, li rende modificabili e cancella punteggi e cronologia; occorre poi avviare nuovamente l'incontro.
