# Type_alias

Richiede OCaml 5.x e Dune 3.x; non sono necessarie librerie esterne oltre alla libreria standard OCaml.

Eseguire l'esempio dalla directory del progetto:

```sh
dune exec ./example.exe
```

L'esempio espande `Pair<int>` in `(int * int)` e segnala il ciclo `A -> B -> A`, sia nelle diagnostiche delle dichiarazioni sia nella richiesta che raggiunge `A`.
