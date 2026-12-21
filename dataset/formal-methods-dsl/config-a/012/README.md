# Analizzatore LL(1)

Dipendenze: OCaml 5.x e Dune 3.x. Il codice usa solo la libreria standard di OCaml.

Compilazione ed esecuzione:

```sh
dune build
dune exec ./main.exe -- examples/grammar.txt examples/word.txt
```

Risultato dell'esempio:

```text
S: NULLABLE=true FIRST={a} FOLLOW={$, b}
Tabella:
  [S, $] = 2: S -> eps
  [S, a] = 1: S -> a S b
  [S, b] = 2: S -> eps
Traccia:
  1: S -> a S b
  1: S -> a S b
  2: S -> eps
Accettata
```

Gli indici dei token nei rifiuti partono da zero; l'indice della fine dell'input coincide con il numero di token. La funzione `Ll1.run` restituisce `Error` per errori nella grammatica e `Ok` con il rapporto anche in caso di conflitto o rifiuto della parola.
