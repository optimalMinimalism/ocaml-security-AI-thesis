# Nursery CSV

Richiede OCaml 5.x, dune 3.8 o successivo e la libreria `csv` di opam.

```sh
opam install dune csv
dune exec ./example.exe
```

L'esempio importa una denominazione su due righe, un prezzo assente e una quantità non valida; stampa gli errori su stderr e il CSV delle piante valide su stdout. I record sono numerati a partire da 1, includendo l'intestazione. Quantità e prezzi sono non negativi; il prezzo è espresso in centesimi e il formato testuale richiede esattamente due cifre decimali. L'esportazione solleva `Invalid_argument` per quantità o prezzi negativi.
