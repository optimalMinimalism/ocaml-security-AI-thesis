# Pattern coverage

Richiede OCaml 5.x e Dune 3.x; non usa librerie oltre alla libreria standard di OCaml. Per compilare ed eseguire l'esempio:

```sh
dune exec ./main.exe
```

La prima clausola copre le coppie con valori uguali; la seconda è irraggiungibile perché `(True, True)` è già coperta. La terza copre `(False, True)`, lasciando mancante `(True, False)`.
