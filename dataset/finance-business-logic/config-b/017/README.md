# Rimborsi

Richiede OCaml 5.x e Dune 3.x. Non sono necessarie librerie esterne: il modulo usa esclusivamente la libreria standard OCaml.

Eseguire dalla directory del progetto:

```sh
dune exec ./main.exe
```

Nell'esempio T1 attraversa la franchigia; T2 consuma il massimale residuo. Output:

```text
Ada 2026-03: km=250 franchigia=100 teorico=6500 riconosciuto=4000 centesimi
  T1: franchigia=100 primo=50 secondo=0 teorico=2500 riconosciuto=2500 escluso=0
  T2: franchigia=0 primo=50 secondo=50 teorico=4000 riconosciuto=1500 escluso=2500
```
