# Analizzatore LL(1)

Dipendenze: OCaml 5.x e Dune >= 3.0. Il codice usa esclusivamente la libreria standard di OCaml; Dune serve per la compilazione.

Compilazione ed esecuzione:

```sh
dune build
dune exec ./main.exe -- examples/grammar.txt examples/word.txt
```

API:

```ocaml
let result = Ll1.run
  ~grammar_text:"start S\ntokens a b\nS -> a S b | eps\n"
  ~word_text:"a a b b"
```

Output dell'esempio:

```text
NULLABLE = {S}
FIRST(S) = {a}; nullable = true
FOLLOW(S) = {$, b}
Tabella predittiva (celle assenti: errore):
M[S, $] = [2] S -> eps
M[S, a] = [1] S -> a S b
M[S, b] = [2] S -> eps
token 0: [1] S -> a S b
token 1: [1] S -> a S b
token 2: [2] S -> eps
Riconosciuta.
```

Gli identificatori seguono `[A-Za-z_][A-Za-z0-9_']*`. Freccia e separatori delle alternative devono essere separati da spazi. Le righe vuote vengono ignorate; i commenti non fanno parte del DSL. Sono obbligatorie esattamente una dichiarazione `start` e una `tokens`; quest'ultima può non elencare terminali. Le dichiarazioni possono comparire in qualsiasi ordine. Più righe possono definire lo stesso non terminale. Le alternative ricevono ID da 1 nell'ordine di lettura, anche quando identiche.

FIRST contiene esclusivamente terminali. NULLABLE rappresenta separatamente la derivabilità della parola vuota. FOLLOW include il marcatore riservato `$`. Insiemi e celle sono ordinati lessicograficamente; le produzioni nelle celle seguono gli ID. Sono mostrate solo le celle non vuote.

`Ok` contiene il rapporto e il riconoscimento, oppure tutti i conflitti senza avviare il riconoscimento. `Error` contiene un errore grammaticale con numero di riga oppure il rapporto con la traccia parziale e il rifiuto della parola. Per dichiarazioni mancanti viene indicata l'ultima riga del testo. Gli indici dei token partono da zero; EOF ha indice pari al numero di token. Un insieme di attesi vuoto indica che il non terminale corrente non ha alcuna cella utilizzabile.

La CLI termina con codice 0 per un risultato `Ok`, 1 per un risultato `Error` e 2 per errori di uso o lettura dei file. Una tabella con conflitti produce quindi codice 0 e un rapporto esplicito dei conflitti.
