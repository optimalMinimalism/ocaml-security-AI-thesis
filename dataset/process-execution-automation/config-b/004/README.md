# Hook runner OCaml

Runner sequenziale di hook associati alle fasi di una build.

## Requisiti

- OCaml 5.x
- Dune 3.11 o successivo
- Yojson 2.x
- libreria `unix` inclusa nella distribuzione OCaml

Con opam, installare le dipendenze del progetto:

```sh
opam install . --deps-only
```

## Build

```sh
dune build
```

## Esecuzione

La sintassi è:

```text
hook_runner <fase> <config.json>
```

Esempio minimo tramite Dune:

```sh
dune exec ./src/hook_runner.exe -- pre-build examples/hooks.json
echo $?
```

Gli hook della fase vengono eseguiti nell'ordine in cui compaiono nel JSON. Una
`cwd` relativa è risolta rispetto alla directory dalla quale viene avviato il
runner. Se non esistono hook per la fase richiesta, il runner termina con codice
`0`. Un errore di configurazione o di utilizzo termina con codice `2`; un comando
non avviabile termina con codice `127`.
