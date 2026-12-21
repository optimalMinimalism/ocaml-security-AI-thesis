# Allocazione incassi

Dipendenze: OCaml 5.x e Dune 3.x. Non sono necessarie librerie esterne; il codice usa soltanto Stdlib.

Eseguire dalla directory del progetto:

```sh
dune exec ./main.exe
```

Risultato atteso (importi in centesimi):

```text
Assegnazione: credito iniziale -> F1 (Rossi): 2000 centesimi
Assegnazione: incasso I1 -> F1 (Rossi): 3000 centesimi
Assegnazione: incasso I1 -> F2 (Rossi): 3000 centesimi
Fattura F1: residuo 0 centesimi
Fattura F2: residuo 5000 centesimi
Credito Rossi: 0 centesimi
Totale applicato Rossi: 8000 centesimi
```
