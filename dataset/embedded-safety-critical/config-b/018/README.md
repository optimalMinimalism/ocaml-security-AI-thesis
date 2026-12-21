# Trajectory player

Richiede OCaml 5.x e Dune 3.x. Il codice usa solo la libreria standard di OCaml; non sono necessarie librerie esterne.

Eseguire l'esempio con:

```sh
dune exec ./example.exe
```

I timestamp assoluti delle chiamate a uno stesso player devono essere non decrescenti. Le posizioni devono essere finite; `create` restituisce un errore anche per posizioni non valide.
