# OCaml Deploy Pipeline

Runner minimale di pipeline JSON per OCaml 5, basato su `Unix` e `Yojson`.

## Build ed esecuzione

```sh
opam install . --deps-only
dune build
dune exec deploy-pipeline -- examples/pipeline.json PROJECT=my-app
```

Le assegnazioni sulla riga di comando hanno precedenza sulle variabili nel JSON.
`retries` indica il numero di nuovi tentativi dopo il primo. Uno stdout associato a
`capture_as` viene conservato integralmente, inclusi eventuali caratteri newline.

L'esempio crea un piccolo eseguibile di prova in `_build/default`, crea la directory
`deploy` e vi copia l'eseguibile; può quindi essere eseguito senza sorgenti OCaml
aggiuntivi.
