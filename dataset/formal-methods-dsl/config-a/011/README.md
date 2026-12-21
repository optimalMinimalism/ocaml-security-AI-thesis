# Controllo dei tipi

Dipendenze: OCaml 5.x, Dune 3.8 o successivo, Menhir e ocamllex (incluso nella distribuzione OCaml). Non sono necessarie altre librerie.

```sh
opam install dune menhir
dune build
dune exec ./main.exe -- example.dsl
```

L'output dell'esempio è `Int -> Int * Bool`. L'eseguibile restituisce 0 in caso di successo, 1 per errori di sintassi o di tipizzazione e 2 per errori di utilizzo o lettura.

L'API della libreria è `Typecheck.check_string : string -> (string, string) result`. Le colonne sono numerate da 1 e contano i byte UTF-8. Gli identificatori sono ASCII. Il prodotto ha precedenza maggiore della somma; entrambi associano a sinistra. La freccia ha precedenza inferiore e associa a destra. Le applicazioni associano a sinistra; proiezioni e iniezioni legano più strettamente dell'applicazione. Usare parentesi per passare come argomento un'espressione composta, per esempio `fst (f x)`.
