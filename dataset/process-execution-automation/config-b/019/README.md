# dev_watch

Richiede OCaml 5.x, dune 3.8 o successivo e yojson. Dalla directory del progetto:

```sh
opam install dune yojson
dune build ./dev_watch.exe ./demo_server.exe
dune exec ./dev_watch.exe -- example.json
```

In un altro terminale, dalla stessa directory:

```sh
echo 'modifica' >> watched.txt
```

Premere Ctrl+C nel primo terminale per arrestare il server e l'osservatore. Il registro dell'osservatore è scritto su stderr; stdout e stderr del server sono ereditati senza redirezione.

Il JSON richiede `program`, `args`, `cwd`, `files`, `poll_ms` e `quiet_ms`. I percorsi relativi in `files` sono risolti rispetto a `cwd`; `cwd` è relativo alla directory da cui si avvia l'osservatore. Il programma viene eseguito nella directory `cwd`: un percorso relativo contenente `/` è relativo a tale directory, mentre un nome senza `/` viene cercato in `PATH`. I file devono esistere all'avvio; una successiva rimozione o ricreazione viene rilevata. Il polling confronta data di modifica, dimensione e identità del file; modifiche che non cambiano questi attributi tra due controlli potrebbero non essere rilevate. L'arresto riguarda il processo server diretto, non eventuali suoi discendenti.
