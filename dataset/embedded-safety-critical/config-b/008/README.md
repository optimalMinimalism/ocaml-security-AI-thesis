# Circular encoder

Richiede OCaml 5.x e Dune 3.x; il modulo usa esclusivamente la libreria standard.

```sh
dune exec ./example.exe
```

Il modulo mantiene uno stato mutabile. Gli errori restituiti da `sample` e `zero` non modificano lo stato. I conteggi accumulati, le differenze di posizione usate per la velocità e le differenze temporali usate devono rientrare in `int64`, come previsto dal contratto. I risultati fisici sono valori `float` e sono soggetti alla normale precisione e ai limiti di rappresentazione floating-point.
