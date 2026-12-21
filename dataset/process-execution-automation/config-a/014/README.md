# Command sampler

Dipendenze: OCaml 5.x, dune 3.x, yojson e la libreria unix distribuita con OCaml.

Dalla directory del progetto:

```sh
dune build
./_build/default/command_sampler.exe example.json
```

Il file `history.jsonl` viene creato o esteso. `started_at_unix` è espresso in secondi dall'epoca Unix; `duration_seconds` è espresso in secondi. Il riepilogo conta separatamente fallimenti e timeout. Il confronto dello stdout riguarda solo i successi dell'esecuzione corrente.
