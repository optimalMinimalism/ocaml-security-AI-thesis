# Cli_cases

Dipendenze: OCaml 5.x, dune >= 3.8 e yojson (`opam install dune yojson`). La libreria unix è inclusa in OCaml.

Esempio dalla radice del progetto:

```sh
dune build
_build/default/main.exe _build/default/example_program.exe example/cases.json
```

Gli eventuali argomenti comuni seguono il percorso del file JSON. I percorsi dei file nei casi sono relativi alla directory del file JSON. `run_suite` accetta invece direttamente i percorsi forniti dal chiamante. Il rapporto usa `passed`, `failed` e `unexecutable`; quest'ultimo indica errori di lettura o avvio. Il programma da collaudare deve terminare autonomamente. L'output è rappresentato come stringa JSON e dovrebbe essere UTF-8 valido.
