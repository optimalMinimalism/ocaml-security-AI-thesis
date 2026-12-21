# Constant folding

Richiede OCaml 5.x e Dune 3.x; non sono necessarie librerie esterne oltre alla libreria standard di OCaml.

Eseguire l'esempio con:

```sh
dune exec ./main.exe
```

L'esempio semplifica `if true then (2 + 3) + x else 1 / 0`. Il risultato è `(5 + x)`, con due sostituzioni e nessuna diagnostica: il ramo contenente la divisione per zero non viene visitato.
