# Tabellone partenze

Richiede OCaml 5.x e opam. Da questa cartella, con uno switch OCaml 5.x attivo:

```sh
opam install . --deps-only
opam exec -- dune build main.bc.js
```

Aprire `index.html` nel browser. Lo script compilato viene caricato dal percorso locale `_build/default/main.bc.js`: non occorre un server e non vengono effettuate richieste di rete.

Il modulo espone:

```ocaml
Departure_board.mount root ~now:480 departures
```

`main.ml` contiene cinque partenze delle linee 10 e 20. All'avvio A01 è visibile con attesa zero; A02 e A03 hanno entrambe orario effettivo 08:15 e vengono ordinate per ID. Il filtro dei trenta minuti include A04 alle 08:30 ed esclude A05 alle 08:50.

Il pannello elenca sempre tutte le partenze. Per esempio, assegnando 20 minuti ad A01 il suo orario effettivo diventa 08:20. Inserendo un nuovo ritardo si sostituisce il precedente. I valori vuoti, frazionari, negativi o fuori dall'intervallo di `int` producono un messaggio senza modificare lo stato.

Ogni pressione di «Avanza di un minuto» aggiorna orologio e tabellone mantenendo i filtri. Gli orari mostrano sempre il giorno, a partire dal giorno 0; il minuto 1440 corrisponde a «Giorno 1 · 00:00». I calcoli degli orari usano Int64, compresa la somma di minuto programmato e ritardo.
