# Analisi della liveness

Richiede OCaml 5.x, dune e yojson. Per esempio, con opam:

```sh
opam install dune yojson
dune build
dune exec ./main.exe -- example.json
```

Il risultato atteso dell'esempio è in `example-output.json`. L'eseguibile accetta un unico percorso JSON e stampa il risultato su standard output. Gli errori sono stampati su standard error con codice di uscita diverso da zero.

La libreria espone `Liveness.analyze : Yojson.Basic.t -> Yojson.Basic.t`. Il risultato contiene `blocks` e `instructions` come liste ordinate per ID e `dead_assignments` come lista ordinata di ID. Tutti gli insiemi di variabili sono liste ordinate lessicograficamente. L'analisi include anche i blocchi non raggiungibili da `entry`.
