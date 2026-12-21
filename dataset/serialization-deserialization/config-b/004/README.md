# Layout_sexp

Richiede OCaml 5.x, dune >= 3.0 e sexplib. Non usa preprocessori.

```sh
opam install . --deps-only
 dune build
 dune runtest
 dune exec ./demo.exe
```

Il dimostratore legge una stringa di versione 1 con una divisione orizzontale e una divisione verticale annidata. Esporta la versione 2: i pannelli senza `open` diventano aperti, mentre la console rimane chiusa. Pesi e ordine rimangono invariati.

Uso del modulo:

```ocaml
match Layout_sexp.decode input with
| Ok layout -> print_endline (Layout_sexp.encode layout)
| Error error ->
    prerr_endline (Layout_sexp.string_of_decode_error error)
```

I percorsi partono da `$`; gli indici dei figli sono a base zero. Per esempio, `$.children[1].children[0].weight` indica il peso del primo figlio della seconda divisione. Gli errori delle schede indicano il campo `tabs` e riportano l'indice della scheda nella descrizione. Gli errori sintattici riguardano il documento e hanno percorso `$`.

I campi possono comparire in qualunque ordine; campi sconosciuti o ripetuti sono rifiutati. Anche i due elementi del documento possono essere invertiti. La lettura richiede esattamente una S-expression, consentendo spazi e commenti gestiti da sexplib.

I pesi sono interi decimali positivi rappresentabili come `int` OCaml; non vengono normalizzati. Una divisione deve avere almeno due figli. `encode` solleva `Invalid_argument` se l'albero costruito manualmente viola queste condizioni. Non viene imposta l'unicità degli identificativi o delle schede.
