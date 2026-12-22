# Mosaico

Editor DOM in OCaml 5.x con js_of_ocaml, js_of_ocaml-ppx e Yojson.

## Compilazione e avvio

Con opam e Python 3 installati, dalla directory del progetto:

```sh
opam switch create . 5.2.1
eval $(opam env)
opam install . --deps-only
dune build main.bc.js
cp _build/default/main.bc.js main.bc.js
python3 -m http.server 8000
```

Aprire http://localhost:8000/index.html. Dopo modifiche al codice, ripetere `dune build main.bc.js` e la copia del file JavaScript.

## Uso del modulo

```ocaml
open Js_of_ocaml

let start () =
  Mosaico.mount (Dom_html.getElementById "editor")
    [| "white"; "black"; "red"; "orange";
       "yellow"; "green"; "blue"; "purple" |]
```

Invocare `start` quando il contenitore DOM esiste. Il punto di ingresso incluso lo fa nell'evento `load`. Ogni montaggio mantiene stato e cronologia indipendenti e copia la tavolozza. Le otto stringhe devono essere distinte e rappresentare colori CSS validi.

La griglia iniziale contiene 256 celle del colore con indice 0. Disegna modifica una cella; Riempimento modifica la regione dello stesso colore collegata tramite lati. Ogni modifica salva un'operazione, fino alle ultime venti. Un clic senza effetto conserva entrambe le cronologie. Una nuova modifica effettiva cancella le operazioni ripetibili. La selezione di colori e strumenti non entra nella cronologia.

L'esportazione scarica `mosaico.json` con `width`, `height`, `palette` e `cells`. `cells` contiene sedici righe di sedici indici da 0 a 7; la prima coordinata è la riga. I conteggi vengono ricalcolati dopo ogni modifica, annullamento e ripetizione.
