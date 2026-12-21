# Coverage

Richiede OCaml 5.x, dune >= 3.0 e yojson. Nessun'altra libreria esterna.

## Compilazione ed esecuzione

Con un ambiente opam OCaml 5.x attivo:

```sh
opam install dune yojson
dune build
dune exec ./main.exe < examples/input.json
```

L'output atteso è in `examples/expected.json` (a meno della formattazione). La seconda clausola si sovrappone alla prima sulla combinazione `["A", "A"]`; `["B", "B"]` resta scoperta.

## API

```ocaml
let result = Coverage.analyze document
```

`document` e `result` hanno tipo `Yojson.Basic.t`. Gli identificativi delle clausole vengono conservati senza conversioni.

Il prodotto segue gli ordini dei costruttori dichiarati e l'ordine delle colonne; l'ultima colonna varia più velocemente. Un array booleano registra le combinazioni già coperte. Le clausole vengono analizzate nell'ordine originale, senza eseguire azioni. Con zero clausole, tutte le combinazioni risultano mancanti.

Le classificazioni sono `irraggiungibile`, `parzialmente sovrapposta` e `priva di sovrapposizioni`.

Per N combinazioni, K colonne e C clausole, il tempo è O((C + 1)NK), esclusa la lettura del documento; lo spazio di lavoro è O(NK), oltre all'output. Il limite di 10000 combinazioni è verificato prima di costruire il prodotto.
