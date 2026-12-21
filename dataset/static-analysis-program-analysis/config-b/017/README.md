# Available_expr

Richiede OCaml 5.x, Dune 3.x e Yojson. Ad esempio: `opam install dune yojson`.

Esecuzione: `dune exec ./main.exe < example-input.json`. Il risultato è scritto su stdout; gli errori sono scritti su stderr con codice di uscita diverso da zero. Il modulo esporta `Available_expr.analyze : program -> report`.

## Schema JSON

L'input è un oggetto con `entry` (stringa) e `blocks` (array). Ogni blocco contiene `id` (stringa), `successors` (array di stringhe) e `instructions` (array ordinato). Ogni istruzione è uno dei seguenti oggetti:

- `{"kind":"copy","dst":"x","src":"y"}`
- `{"kind":"const","dst":"x","value":1}`: `value` è un intero OCaml rappresentabile.
- `{"kind":"binary","dst":"z","op":"add","left":"x","right":"y"}`: `op` è `add`, `sub` oppure `mul`.

L'output contiene `universe` (espressioni di tutti i blocchi, anche irraggiungibili), `blocks` (solo blocchi raggiungibili, con `id`, `available_in` e `available_out`) e `repeated` (oggetti con `block`, `index` da zero ed `expr`). Un'espressione è un oggetto con `op`, `left` e `right`. Blocchi e segnalazioni sono ordinati per ID, poi le segnalazioni per indice; le espressioni sono ordinate lessicograficamente per op, operando sinistro e operando destro. Gli ID sono confrontati come stringhe OCaml.

`example-input.json` e `example-output.json` illustrano una confluenza: entrambi i rami valutano `add(a,b)`, ma uno riassegna `a`, quindi l'espressione non è disponibile all'ingresso di `join`. La seconda valutazione in `join` è ripetuta.
