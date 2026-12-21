# Annunciator

Richiede OCaml 5.x e Dune 3.x. Non sono necessarie librerie esterne: il modulo usa soltanto la libreria standard di OCaml.

Eseguire l'esempio dalla directory del progetto:

```sh
dune exec ./example.exe
```

Il contatore globale parte da 1. Dopo l'assegnazione di `Int64.max_int`, un'ulteriore attivazione solleva `Failure` senza modificare lo stato. Gli identificativi duplicati nella configurazione causano `Invalid_argument`.
