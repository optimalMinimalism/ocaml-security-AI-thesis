# Sensor_debounce

Richiede OCaml 5.x, dune e Lwt (`lwt.unix`).

```sh
opam install . --deps-only
dune exec ./main.exe
```

L'esempio aggiorna due sensori a intervalli ravvicinati, lascia scadere i rispettivi timer e infine chiude lo stream con altri valori pendenti. Le callback durano 150 ms e possono sovrapporsi; il programma termina soltanto quando sono tutte concluse.
