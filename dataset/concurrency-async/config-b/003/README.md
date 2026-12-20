# Description_cache

Richiede OCaml 5.x, Dune >= 3.0 e Lwt (libreria `lwt.unix`). Non richiede PPX.

Con uno switch opam OCaml 5.x attivo:

```sh
opam install 'dune>=3.0' lwt
opam exec -- dune exec ./main.exe
```

L'esempio usa un orologio logico controllato e mostra due richieste simultanee con un solo caricamento, un accesso prima della scadenza, un rinnovo alla scadenza esatta e un errore condiviso seguito da un nuovo tentativo riuscito.

La cache va usata nello stesso dominio, senza cancellare le promesse restituite. Chiavi diverse non condividono alcun blocco: i rispettivi caricamenti possono avanzare simultaneamente. Le voci scadute vengono sostituite al successivo `get`, senza pulizia periodica.
