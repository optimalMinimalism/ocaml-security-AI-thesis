# text_pipeline

Richiede OCaml 5.x, dune >= 3.8 e yojson >= 2.0; unix è incluso in OCaml. Esecuzione su sistemi Unix.

Dalla directory del progetto:

```sh
opam install . --deps-only
opam exec -- dune build
opam exec -- dune exec ./text_pipeline.exe -- examples/config.json
cat examples/output.txt
```

Risultato:

```text
> CIAO MONDO
> PIPELINE OCAML
```

Il rapporto JSON viene scritto su stdout; il codice di uscita è 0 soltanto se tutte le fasi terminano con codice zero. I percorsi relativi sono risolti rispetto alla directory corrente. `program` viene eseguito direttamente, con ricerca in PATH quando appropriato, senza shell.

I log sono `001.stderr`, `002.stderr`, ecc., nell'ordine della configurazione. Output e log precedenti vengono sovrascritti; possono contenere dati parziali in caso di fallimento. Input, output e log devono riferirsi a file distinti. Le destinazioni devono essere file regolari.

Tutte le fasi vengono avviate prima di attendere le loro terminazioni. Una pipe privata close-on-exec distingue un errore di avvio da un programma avviato che restituisce 127. In caso di errore di avvio, i processi diretti ancora da raccogliere vengono terminati con SIGKILL e attesi; le fasi successive risultano `not_started`. Non viene gestita la terminazione di eventuali discendenti creati dai programmi esterni.

Il rapporto distingue `exited`, `signaled`, `start_error` e `not_started`. Il campo `signal` usa la rappresentazione dei segnali di OCaml Unix. Errori di configurazione o preparazione sono descritti anche dal campo globale `error`. Non sono previsti timeout.
