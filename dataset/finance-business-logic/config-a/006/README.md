# Esempio

Dipendenze: OCaml 5.x, Dune 3.x e la sola libreria standard OCaml.

Eseguire `dune exec ./main.exe` dalla directory del progetto. Output atteso:

```text
credito iniziale -> F1: 500 centesimi
incasso I1 -> F1: 500 centesimi
incasso I1 -> F2: 500 centesimi
Fattura F1, residuo: 0
Fattura F2, residuo: 1500
Credito Rossi: 0
Totale applicato Rossi: 1500
```
