# Analizzatore LL(1)

Dipendenze: OCaml 5.x e Dune 3.x; non sono necessarie librerie esterne.

```sh
dune build
dune exec ./main.exe -- examples/grammar.txt examples/word.txt
```

La libreria espone `Ll1.run ~grammar_text ~word_text`, che restituisce `Ok` con il rapporto o `Error` per una grammatica non valida. Un rifiuto della sequenza è incluso nel rapporto `Ok`; gli indici dei token partono da zero. Gli identificatori iniziano con una lettera ASCII o `_` e proseguono con lettere ASCII, cifre o `_`. `eps` e `$` sono riservati. Le celle vuote della tabella sono omesse. In caso di conflitti non viene analizzata la sequenza.

Per i file di esempio il risultato è:

```text
NULLABLE = {S}
FIRST:
  S = {a}
FOLLOW:
  S = {$, b}
Tabella:
  (S, $): 2: S -> eps
  (S, a): 1: S -> a S b
  (S, b): 2: S -> eps
Conflitti: nessuno
Riconosciuta
Traccia:
1: S -> a S b
1: S -> a S b
2: S -> eps
```
