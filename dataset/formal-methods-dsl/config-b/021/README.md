# DSL tipato

Richiede OCaml 5.x, Dune >= 3.0 e Menhir >= 20220210. ocamllex è incluso in OCaml; il codice usa soltanto la libreria standard e il parser generato da Menhir, senza menhirLib.

## Compilazione ed esecuzione

Con un ambiente opam OCaml 5.x attivo:

```sh
opam install . --deps-only
dune build
dune runtest
dune exec bin/main.exe -- examples/minimal.dsl
```

Output:

```text
Int -> Int * Bool
```

Il file di esempio contiene:

```text
fun (x : Int) -> (x, true)
```

L'eseguibile legge un solo termine senza eseguirlo. Scrive il tipo su stdout oppure la diagnostica su stderr. Codici di uscita: 0 successo, 1 errore di sintassi/tipizzazione, 2 uso o I/O errato.

## API

La libreria Dune `typed_dsl` espone:

```ocaml
Typed_dsl.Typecheck.check_string : string -> (string, string) result
```

Esempio da un modulo collegato alla libreria:

```ocaml
let () =
  match Typed_dsl.Typecheck.check_string "fun (x : Int) -> (x, true)" with
  | Ok ty -> print_endline ty
  | Error message -> prerr_endline message
```

## Sintassi e convenzioni

I prodotti hanno precedenza maggiore delle somme, che hanno precedenza maggiore delle frecce. Prodotti e somme associano a sinistra; le frecce a destra. La stampa canonica conserva la struttura esatta dei tipi, senza identificare prodotti o somme diversamente associati.

L'applicazione associa a sinistra. Proiezioni e iniezioni sono prefissi con precedenza maggiore dell'applicazione: `fst f x` significa `(fst f) x`; usare `fst (f x)` per proiettare il risultato. Gli operandi complessi dei prefissi e gli argomenti che iniziano con `fun`, `let`, `if` o `case` si racchiudono tra parentesi. I corpi di questi costrutti si estendono quanto possibile.

Gli identificatori seguono `[A-Za-z_][A-Za-z0-9_']*`, escluse le parole riservate. Gli interi sono sequenze di cifre con un eventuale meno iniziale, senza limiti di conversione macchina: vengono soltanto classificati come `Int`. Non sono previsti operatori aritmetici o commenti.

Il file può essere UTF-8; il lessico degli identificatori è intenzionalmente ASCII. Le posizioni partono da 1, le colonne contano punti di codice UTF-8 e ogni tab conta come una colonna. Sono riconosciuti LF, CRLF e CR.

Il let è monomorfo e non ricorsivo; lo shadowing è lessicale. Le annotazioni `inl[B] e` e `inr[A] e` specificano il tipo dell'alternativa assente. Gli errori riportano il tipo atteso e quello trovato; per requisiti strutturali usano schemi come `A -> B`, `A * B` o `A + B`. Le variabili non definite riportano nome e posizione.
