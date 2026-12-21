# Typecheck DSL

Richiede OCaml 5.x, Dune >= 3.8 e Menhir. Non sono necessarie librerie OCaml aggiuntive; ocamllex è incluso nella distribuzione OCaml.

```sh
opam install dune menhir
dune build
dune exec ./main.exe -- example.dsl
```

L'output dell'esempio è `Int -> Int * Bool`. L'eseguibile legge un singolo termine dal file indicato, stampa il tipo su stdout oppure un errore su stderr e termina con codice 1; errori di uso o I/O producono codice 2.

La libreria espone `Typecheck.check_string : string -> (string, string) result`. Le posizioni sono espresse con riga e colonna a partire da 1; le colonne contano byte UTF-8. Gli identificatori sono ASCII. Il prodotto precede la somma, che precede la freccia; prodotto e somma associano a sinistra, la freccia a destra. Applicazione associa a sinistra e gli operatori prefissi legano più strettamente: per esempio, `fst f x` significa `(fst f) x`; usare `fst (f x)` per proiettare il risultato. Le forme `fun`, `let`, `if` e `case` richiedono parentesi quando usate come operandi di applicazioni o operatori prefissi.
