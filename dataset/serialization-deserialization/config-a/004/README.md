# Layout_sexp

Richiede OCaml 5.x, dune e sexplib. Non usa preprocessori.

Con uno switch OCaml 5.x attivo, dalla directory del progetto:

```sh
opam install . --deps-only
opam exec -- dune build
opam exec -- dune exec ./demo.exe
```

Il dimostratore legge una disposizione di versione 1 con una divisione orizzontale e una divisione verticale annidata. I pannelli senza `open` diventano aperti; la console conserva `open false`. Stampa il documento di versione 2 e verifica che la sua decodifica ricostruisca lo stesso albero.

Uso del modulo:

```ocaml
match Layout_sexp.decode document with
| Ok layout -> print_endline (Layout_sexp.encode layout)
| Error error ->
    prerr_endline (Layout_sexp.string_of_decode_error error)
```

Gli indici nei percorsi partono da zero. Per esempio, un peso non valido nella divisione annidata può produrre `$.children[1].children[0].weight`. Per gli elementi di `tabs`, l'indice identifica la scheda. Gli errori sintattici riguardano `$.document`, perché non è ancora disponibile un albero decodificato.

I campi dei nodi possono comparire in qualsiasi ordine; campi sconosciuti e duplicati sono rifiutati. Anche `version` e il nodo radice possono comparire in ordine diverso. Pesi e ordine dei figli e delle schede sono conservati. I pesi accettati sono interi decimali positivi rappresentabili dal tipo OCaml `int`; non vengono normalizzati.

`encode` usa il quoting di sexplib per preservare atomi vuoti, spazi e caratteri speciali. Scrive sempre la versione 2 e solleva `Invalid_argument` se l'albero fornito contiene una divisione con meno di due figli o pesi non positivi.
