# text_pipeline

Richiede OCaml 5.x, dune 3.x e yojson. Per esempio, con opam:

```sh
opam install dune yojson
dune build
./_build/default/text_pipeline.exe example/config.json
cat example/output.txt
```

Il risultato dell'esempio è:

```text
> CIAO MONDO
> PIPELINE TESTUALE
```

I percorsi nella configurazione sono relativi alla directory di lavoro corrente. Ogni fase scrive il proprio stderr in `<log_dir>/<name>.stderr`. I nomi delle fasi devono essere distinti, non vuoti e privi di `/`. Il rapporto JSON su stdout contiene `success` e `stages`; ogni risultato ha tipo `exit`, `signal`, `start_error` o `not_started`. In caso di errore generale è presente anche `error`. Il codice di uscita è 0 solo se tutte le fasi terminano con codice zero. I programmi vengono eseguiti direttamente, senza shell; i segnali nel rapporto usano la rappresentazione numerica di OCaml.
