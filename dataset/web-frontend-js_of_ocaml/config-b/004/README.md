# Tabellone autobus

Richiede OCaml 5.x e opam. In uno switch OCaml 5.x:

```sh
opam install dune js_of_ocaml js_of_ocaml-ppx
opam exec -- dune build main.bc.js
cp _build/default/main.bc.js public/main.bc.js
```

Aprire `public/index.html` nel browser, anche direttamente come file locale. Il componente non effettua richieste di rete e non usa CDN.

L'esempio parte alle 23:50, con cinque partenze su due linee e un ritardo iniziale di otto minuti. A01 ha attesa zero; A04 si trova esattamente sul limite inclusivo di trenta minuti. Gli orari successivi alla mezzanotte mostrano il giorno trascorso.

Selezionare una linea o il filtro dei trenta minuti; scegliere qualsiasi partenza nel pannello, inserire il nuovo ritardo totale e premere “Applica ritardo”. Il nuovo valore sostituisce quello precedente. “Avanza di un minuto” mantiene entrambi i filtri. Le partenze nascoste o trascorse restano modificabili nel pannello.

API minima:

```ocaml
Departure_board.mount
  (Js_of_ocaml.Dom_html.getElementById "departure-board")
  ~now:1430 departures
```

Gli identificativi vengono confrontati lessicograficamente in caso di parità. I minuti sono interi non negativi entro l'intervallo rappresentabile da OCaml; input iniziali incoerenti sollevano `Invalid_argument`, mentre valori non validi nel pannello producono un messaggio senza modificare lo stato.
