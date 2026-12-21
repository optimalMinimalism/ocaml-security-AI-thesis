# DSL funzionale tipato

Il programma analizza un solo termine e ne calcola il tipo senza eseguirlo. Usa OCaml 5.x, la libreria standard, Menhir e ocamllex. Non richiede menhirLib né altre librerie di esecuzione.

## Dipendenze e compilazione

In un ambiente opam con OCaml 5.x:

```sh
opam install . --deps-only
 dune build
```

Esecuzione:

```sh
dune exec ./main.exe -- example.dsl
```

Il file `example.dsl` contiene:

```text
fun (x : Int) -> (x, true)
```

Output:

```text
Int -> Int * Bool
```

Il codice di uscita è 0 in caso di successo, 1 per errori del DSL e 2 per errori di utilizzo o lettura. Il tipo va su stdout, gli errori su stderr.

## API

La libreria Dune `typed_dsl` espone:

```ocaml
Typecheck.check_string : string -> (string, string) result
```

Esempio da un modulo collegato alla libreria:

```ocaml
let result =
  Typecheck.check_string "fun (x : Int) -> (x, true)"
(* Ok "Int -> Int * Bool" *)
```

## Sintassi e precedenza

I tipi hanno precedenza decrescente: parentesi e tipi base, prodotto `*`, somma `+`, freccia `->`. Prodotti e somme associano a sinistra; le frecce a destra. La stampa canonica conserva esattamente la struttura dei tipi: per esempio `Int * (Bool * Int)` richiede le parentesi, mentre `Int -> Bool -> Int` no.

L'applicazione associa a sinistra. Proiezioni e iniezioni sono operatori prefissi con precedenza superiore all'applicazione: `fst f x` significa `(fst f) x`; usare `fst (f x)` per proiettare il risultato di una chiamata. Funzioni, let, condizionali e case si estendono a destra; racchiuderli tra parentesi quando vengono usati come argomenti o operandi prefissi.

Esempi aggiuntivi:

```text
let id = fun (x : Int) -> x in id 42
if true then (1, false) else (2, true)
case inl[Bool] 7 of inl x -> x | inr y -> 0
fun (s : Int + Bool) -> case s of inl x -> true | inr y -> y
```

Gli identificatori seguono `[A-Za-z_][A-Za-z0-9_']*`, escluse le parole riservate. Gli interi sono sequenze decimali con segno meno facoltativo e senza limite di grandezza imposto dal controllore: vengono conservati come testo e non valutati. Non sono previsti commenti o operatori aritmetici.

Il let è monomorfo e non ricorsivo. Ogni legame vale soltanto nel proprio corpo; i parametri e i pattern di case possono nascondere legami esterni. Non esistono conversioni implicite.

Gli errori riportano riga e colonna a partire da 1. Le colonne contano punti di codice UTF-8, con ogni tabulazione contata come una colonna. Sono riconosciuti i terminatori LF, CRLF e CR. Per le regole non applicabili sono indicati il tipo atteso (eventualmente come forma strutturale, ad esempio `A * B`) e quello ottenuto; per rami incompatibili sono indicati entrambi i tipi. Una variabile libera produce il nome e la posizione.
