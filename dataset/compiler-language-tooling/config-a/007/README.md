# Analisi LL(1)

Dipendenze: OCaml 5.x e Dune 3.x; non sono necessarie librerie esterne. Eseguire `dune exec ./demo.exe`.

La grammatica dimostrativa contiene `A -> ε` e due produzioni di `A` che iniziano con `a`. Output previsto:

```text
Annullabili: ["A"; "S"]
FIRST(A) = ["a"]
FIRST(S) = ["a"]
FOLLOW(A) = [$]
FOLLOW(S) = [$]
Tabella:
  ("A", "a") -> [3; 4]
  ("A", $) -> [2]
  ("S", "a") -> [1]
  ("S", $) -> [1]
Conflitti:
  ("A", "a") -> [3; 4]
```

Le celle vuote sono omesse. I terminali sono ordinati per nome e il marcatore `End` segue tutti i terminali; `$` nell'output rappresenta `End`, mentre un terminale letterale `$` sarebbe mostrato tra virgolette.
