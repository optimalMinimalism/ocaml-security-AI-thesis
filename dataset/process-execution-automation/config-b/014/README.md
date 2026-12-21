# Command sampler

Dipendenze: OCaml 5.x, dune 3.x, yojson e la libreria standard unix. Per esempio: `opam install dune yojson`.

Dalla directory del progetto:

```sh
dune build
./_build/default/command_sampler.exe example.json
cat history.jsonl
```

Il riepilogo è un oggetto JSON su stdout; `failures` non include i timeout, conteggiati separatamente. `changed` confronta soltanto i successi della sessione corrente. Il programma viene eseguito direttamente, senza shell; i percorsi relativi sono risolti rispetto alla directory corrente. Le stringhe dei flussi sono serializzate come stringhe JSON e dovrebbero contenere testo UTF-8 valido. Lo storico viene creato se necessario e aggiunto in coda; non è previsto l'accesso concorrente allo stesso file da parte di più istanze.
