# OCaml Pipeline Runner

Un piccolo runner di pipeline JSON per OCaml 5, basato su `Unix` e `Yojson`.

## Build

```sh
opam install . --deps-only
dune build
```

## Esecuzione

```sh
dune exec ocaml-pipeline-runner -- examples/pipeline.json PROJECT=my-app
```

Le variabili passate sulla riga di comando sovrascrivono quelle omonime presenti nel JSON. `retries` indica il numero di tentativi aggiuntivi dopo il primo. Per esempio, `"retries": 2` permette al massimo tre esecuzioni dello step.

Ogni comando è eseguito tramite `/bin/sh -c`, nella `cwd` configurata e con l'ambiente del processo padre più le variabili definite in `environment`. `stdout` e `stderr` sono acquisiti separatamente. Il valore salvato da `capture_as` è lo stdout integrale, inclusi eventuali caratteri newline finali.
