# Watering board

Richiede OCaml 5.x, opam e Dune. Le dipendenze OCaml sono dichiarate in watering_app.opam; Python serve soltanto per il server statico dell'esempio.

Dalla directory del progetto, con uno switch OCaml 5.x attivo:

```sh
opam install . --deps-only
opam exec -- dune build main.bc.js
python3 -m http.server 8000
```

Aprire http://localhost:8000/index.html. Il JavaScript prodotto è `_build/default/main.bc.js`.

L'esempio usa il 21 dicembre 2026: Monstera è in ritardo di 4 giorni, Pothos scade oggi e Sansevieria fra 8 giorni. I filtri per stanza e stato si combinano; il filtro «Da annaffiare oggi» include soltanto le scadenze odierne, mentre «In ritardo» include quelle precedenti.

Il modulo espone `Watering_board.mount contenitore ~today piante`. Date e piante sono record definiti nell'interfaccia; `date_of_string` interpreta date gregoriane nel formato YYYY-MM-DD. Le scadenze sono confrontate come numeri di giorni di calendario, senza usare orari o fusi orari. A parità di scadenza si usa il nome con `String.compare`, poi l'identificativo per rendere deterministico l'ordine dei nomi identici.

Ogni registrazione salva la data precedente e sostituisce l'unico annullamento disponibile. Annullare consuma tale possibilità e mantiene i filtri selezionati. Anche una seconda registrazione nella stessa giornata sostituisce l'annullamento precedente. Lo stato dura fino al ricaricamento della pagina o a un nuovo montaggio del componente; la data corrente rimane quella passata al montaggio.
