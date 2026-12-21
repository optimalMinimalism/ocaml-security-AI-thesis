# Ricevitore seriale

Richiede OCaml 5.x e Dune 3.x. Non sono necessarie librerie OCaml oltre alla libreria standard.

Eseguire l'esempio con:

```sh
dune exec ./esempio.exe
```

L'esempio ricostruisce un messaggio frammentato e abbandona un secondo messaggio alla scadenza. I timestamp sono millisecondi signed int64 e devono essere non decrescenti fra gli eventi con timestamp, anche attraverso `Azzera`. Le statistiche sono contatori int64 cumulativi, con aritmetica modulo 2^64 in caso di overflow.
