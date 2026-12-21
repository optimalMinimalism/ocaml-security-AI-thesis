Richiede OCaml 5.x, dune 3.x e yojson. Con opam: `opam install dune yojson`.

Dalla directory del progetto:

```sh
dune build
./_build/default/text_pipeline.exe pipeline.json
cat output.txt
```

I percorsi nella configurazione sono relativi alla directory corrente. Ogni log si trova in `logs/<nome>.stderr`. I nomi delle fasi devono essere distinti e non possono contenere `/`. Il rapporto JSON è scritto su stdout; le fasi non avviate dopo un errore hanno risultato `not_started`.
