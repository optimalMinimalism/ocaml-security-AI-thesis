# Analizzatore LL(1)

## Dipendenze e uso

Richiede OCaml 5.x e Dune >= 3.0. Il codice usa solo la libreria standard; nessuna libreria esterna.

```sh
opam install 'ocaml>=5.0.0' 'dune>=3.0'
dune build
dune exec ./main.exe -- examples/grammar.txt examples/word.txt
```

Il risultato dell'esempio è riportato integralmente in `examples/expected.txt`.

## DSL

Una dichiarazione o produzione per riga; le righe vuote vengono ignorate. Occorrono esattamente una dichiarazione `start S` e una dichiarazione `tokens ...` (anche senza terminali). L'ordine delle righe è libero. I non terminali sono tutti i simboli sul lato sinistro delle produzioni, anche se definiti successivamente.

Gli identificatori seguono `[A-Za-z_][A-Za-z0-9_']*`. `eps` è riservato alla sola alternativa vuota; `$` è riservato alla fine dell'input. Simboli, `->` e `|` devono essere separati da spazi. Non sono previsti commenti. I terminali duplicati e le dichiarazioni duplicate sono errori. Alternative duplicate rimangono produzioni distinte e possono generare conflitti.

Gli identificatori delle alternative partono da 1 e seguono l'ordine di lettura. FIRST contiene esclusivamente terminali; NULLABLE è separato. Gli insiemi e le celle della tabella sono ordinati lessicograficamente. Le celle vuote sono omesse. Ogni conflitto include tutte le produzioni concorrenti, con identificatore e riga originale.

## API

```ocaml
let result =
  Ll1.run
    ~grammar_text:"start S\ntokens a b\nS -> a S b | eps\n"
    ~word_text:"a a b b"
```

`Ok rapporto` indica riconoscimento riuscito oppure presenza di conflitti; in quest'ultimo caso il riconoscimento non parte. `Error rapporto` indica grammatica non valida o parola rifiutata. Un rifiuto conserva insiemi, tabella e traccia delle espansioni precedenti all'arresto. Gli indici dei token partono da zero; l'indice della fine dell'input è il numero di token. I simboli attesi sono quelli della riga della tabella corrente, oppure il terminale in cima alla pila.

Gli errori grammaticali riportano la riga; per dichiarazioni obbligatorie assenti viene indicata la riga successiva alla fine del testo. La CLI termina con codice 0 per un rapporto valido, inclusi i conflitti, 1 per grammatica non valida o rifiuto, 2 per uso errato o problemi I/O.

NULLABLE e FIRST vengono calcolati insieme fino a punto fisso; FOLLOW raggiunge poi il proprio punto fisso. La tabella usa FIRST del lato destro e, per alternative annullabili, FOLLOW del lato sinistro. Il riconoscitore è predittivo e non esegue backtracking.
