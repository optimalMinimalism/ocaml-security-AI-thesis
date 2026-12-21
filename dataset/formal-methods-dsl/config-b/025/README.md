# Analizzatore a intervalli

## Dipendenze e compilazione

Servono OCaml 5.x, Dune >= 3.0, Menhir, Zarith e Yojson. Con opam:

```sh
opam switch create . ocaml-base-compiler.5.2.1
opam install dune menhir zarith yojson
eval $(opam env)
dune build
```

Il progetto usa soltanto queste dipendenze e la libreria standard. Menhir genera il parser durante la compilazione; ocamllex genera il lexer.

## Esecuzione minima

```sh
dune exec ./main.exe -- --widening-delay 0 --narrowing-steps 2 example.dsl
```

Il rapporto atteso è in `example.expected.json`. L'invariante all'ingresso del ciclo L è `[0,3]`; all'asserzione A, x è `[3,3]`. Le applicazioni del funzionale sono due in salita e due in narrowing, incluse quelle che rilevano la stabilizzazione.

## API

La libreria Dune `interval_lab`, non wrapped, espone:

```ocaml
Analyzer.analyze
  ~widening_delay:0
  ~narrowing_steps:2
  "var x in [0, 0]; while L (x < 3) { x := x + 1; } assert A (x == 3);"
```

Il risultato ha tipo `(Yojson.Basic.t, string) result`. Gli errori lessicali, sintattici, di variabili e di etichette riportano riga e colonna, entrambe a partire da 1. I parametri negativi producono un errore di configurazione. Il parser accetta anche commenti `//` e `/* ... */` non annidati.

## Formato e semantica

`loops` e `assertions` sono array ordinati per etichetta tramite `String.compare`. Le variabili negli oggetti `variables` sono ordinate nello stesso modo. Ogni estremo finito è una stringa decimale: questo conserva esattamente tutti gli interi Zarith senza dipendere dai limiti degli interi di `Yojson.Basic`. Gli infiniti sono `"-inf"` e `"+inf"`. Uno stato irraggiungibile è esattamente `{"reachable":false}`. Un intervallo iniziale vuoto rende irraggiungibile l'intero stato iniziale.

Le classificazioni sono `dimostrata`, `contraddetta`, `indeterminata`, `irraggiungibile`. Le asserzioni non filtrano lo stato. Il falso di un'uguaglianza rimuove un valore soltanto se coincide con un estremo finito; non introduce intervalli disgiunti.

Per ogni invocazione di un ciclo si riparte dal suo ingresso E. Ogni applicazione calcola F(I) come join di E e del risultato astratto del corpo filtrato sul ramo vero. Le prime `widening_delay` applicazioni usano il join, le successive il widening standard. Il narrowing sostituisce solo estremi infiniti e si arresta anche quando una sua applicazione non cambia lo stato.

I contatori sono cumulativi per etichetta e includono ogni applicazione effettiva del funzionale durante tutte le rianalisi dei cicli annidati. Comprendono le applicazioni che constatano la stabilizzazione. Dopo aver stabilizzato un ciclo, la fase di analisi rianalizza il suo corpo all'invariante finale per materializzare invarianti annidati coerenti, anche quando l'ultimo passo di narrowing ha cambiato l'ingresso del corpo; queste rianalisi interne sono conteggiate. La successiva visita del rapporto usa esclusivamente gli invarianti memorizzati: non applica funzionali e non incrementa contatori. Solo questa visita classifica le asserzioni, comprese quelle nei rami irraggiungibili.

Il programma DSL non viene eseguito concretamente: assegnamenti, guardie e ricongiungimenti operano esclusivamente sul dominio astratto.
