# Tool inventory

Dipendenze: OCaml 5.x, dune 3.x, yojson e la libreria unix distribuita con OCaml. Per esempio, con opam:

```sh
opam install dune yojson
```

Eseguire l'esempio dalla directory del progetto:

```sh
dune exec ./main.exe -- example.json report.json
```

La configurazione è un array JSON. `program` è il percorso del programma oppure un nome cercato in `PATH`; `args` contiene gli argomenti separati. `cwd` è la directory di lavoro e `version_stream` vale `stdout` oppure `stderr`. La versione è la prima riga non vuota dello stream scelto, privata degli spazi iniziali e finali. Il rapporto contiene un array nello stesso ordine della configurazione; `outcome.kind` indica `exited`, `signaled`, `stopped` oppure `launch_error`.
