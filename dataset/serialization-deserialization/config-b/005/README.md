# Library_archive

Richiede OCaml 5.x, dune e yojson.

```sh
opam install . --deps-only
dune build
dune exec ./demo.exe
```

Il programma genera l'archivio tramite il codec, conferma una transazione che aggiunge un lettore e gli presta un libro, annulla una restituzione, compatta e ricarica. Verifica anche il rollback a EOF e al primo errore.

Lo stato è immutabile. I prestiti nello stato contengono libro e lettore risolti; nei record JSON contengono soltanto i rispettivi identificativi. Gli identificativi dei prestiti devono essere univoci tra quelli attivi; possono essere riutilizzati dopo una restituzione.

`record_of_json` verifica il formato; `load` controlla anche ordine dei record, transazioni, revisioni e relazioni. Gli interi sono limitati all'intervallo degli `int` OCaml. L'ordine delle liste nello stato non è significativo; `compact` le ordina per identificativo e verifica anche gli stati costruiti direttamente dal chiamante.

Le revisioni degli eventi annullati non vengono conservate. Dopo abort, il prossimo evento riparte dalla revisione confermata più uno. Un errore non rende mai visibili modifiche provvisorie. Una transazione aperta a EOF produce un avviso, non un errore.
