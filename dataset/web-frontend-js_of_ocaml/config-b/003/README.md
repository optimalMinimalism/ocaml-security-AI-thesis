# Recipe_scaler

Richiede OCaml 5.x e opam. Nessun servizio remoto a runtime.

## Compilazione

```sh
opam switch create . 5.2.1
opam install . --deps-only
opam exec -- dune build main.bc.js
```

Aprire `index.html` nel browser direttamente dal progetto: carica il JavaScript locale generato in `_build/default/main.bc.js`.

## Utilizzo

`main.ml` contiene una ricetta per quattro porzioni, con masse, volumi e pezzi, e monta il componente con:

```ocaml
Recipe_scaler.mount container example
```

Il contenitore viene svuotato al montaggio. Ogni istanza mantiene stato indipendente. I dati originali restano immutati; quantità visualizzate e conversioni sono sempre calcolate da essi. I selettori partono da «Unità originali», conservando anche unità differenti nella stessa categoria.

## Verifica manuale

- All'avvio: farina 250 g, zucchero 0.04 kg, latte 0.3 l, olio 20 ml, uova 2 pz; cinque ingredienti rimanenti.
- Segnare la farina: quattro ingredienti rimanenti.
- Inserire 3 porzioni: farina 187.5 g e uova 1.5 pz; la spunta resta.
- Selezionare grammi e millilitri: zucchero 30 g, latte 225 ml.
- Inserire `0`, `2.5` o testo: compare un messaggio e restano le ultime dosi valide.
- Premere «Ripristina tutto»: quattro porzioni, unità originali, cinque ingredienti da preparare.

I numeri sono visualizzati con al massimo due decimali, senza zeri finali superflui. Gli interi devono rientrare nel tipo `int` del runtime; calcoli non finiti vengono rifiutati mantenendo le ultime quantità disponibili.
