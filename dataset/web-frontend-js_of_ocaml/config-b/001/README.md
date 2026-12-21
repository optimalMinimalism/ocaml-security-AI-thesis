# Watering_board

Richiede OCaml 5.x, Dune >= 3.11, js_of_ocaml e js_of_ocaml-ppx.

## Installazione e compilazione

```sh
opam switch create . 5.2.1
eval $(opam env)
opam install 'dune>=3.11' js_of_ocaml js_of_ocaml-ppx
dune build main.bc.js
```

Aprire `index.html` nel browser: carica `_build/default/main.bc.js`, senza servizi remoti. In alternativa, dalla cartella del progetto:

```sh
python3 -m http.server 8000
```

Visitare `http://localhost:8000/index.html`.

L'esempio usa il 21 dicembre 2026: Monstera è in ritardo di 4 giorni, Pothos scade oggi e Sansevieria tra 8 giorni.

## Uso del modulo

Costruire le date con `Watering_board.date_of_string`, quindi chiamare:

```ocaml
Watering_board.mount contenitore ~today piante
```

Il contenitore è un `Dom_html.element Js.t`. Il montaggio sostituisce il suo contenuto. Date non valide, intervalli non positivi e identificativi duplicati sollevano `Invalid_argument`.

I filtri stanza e stato si combinano. Le scadenze sono ordinate per giorno e poi per nome (`String.compare`); l'identificativo risolve ulteriori parità. I calcoli usano esclusivamente giorni gregoriani, senza orari, fusi o dipendenze aggiuntive.

Ogni registrazione salva la data precedente e sostituisce l'unico annullamento globale disponibile. Annullare consuma tale possibilità, senza recuperare registrazioni più vecchie. Anche una registrazione ripetuta nello stesso giorno sostituisce l'annullamento. I filtri restano selezionati durante gli aggiornamenti; una pianta può scomparire dal filtro corrente dopo una registrazione e ricomparire annullandola.

Lo stato è locale al montaggio e si perde ricaricando la pagina o rimontando il componente. La data corrente rimane quella fornita al montaggio.
