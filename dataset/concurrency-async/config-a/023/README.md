# Topic_bus

Richiede OCaml 5.x, dune e Lwt con `lwt.unix`. Tutti i produttori e consumatori operano nello stesso ciclo eventi Lwt e nello stesso dominio OCaml.

Con uno switch opam OCaml 5.x attivo, installare le dipendenze ed eseguire:

```sh
opam install . --deps-only
opam exec -- dune exec ./main.exe
```

L'esempio iscrive due consumatori all'argomento `dashboard`, entrambi con capacità 3. Il consumatore veloce legge ogni 5 ms, quello lento ogni 100 ms; il produttore pubblica ogni 20 ms. Il consumatore lento vedrà salti nella numerazione perché la sua coda elimina i messaggi più vecchi quando è piena. I messaggi conservati rimangono in ordine.

`publish` è sincrona: il suo risultato conta le sottoscrizioni aperte che ricevono il nuovo messaggio nella coda o attraverso una lettura pendente, anche se un messaggio precedente viene eliminato dalla coda. Non attende che i consumatori elaborino il messaggio.

`Topic_bus.unsubscribe sub` chiude una singola sottoscrizione; `Topic_bus.close bus` le chiude tutte. Entrambe scartano le code e risolvono con `None` le letture ancora pendenti. Una lettura già risolta conserva il proprio risultato. Le letture successive alla chiusura restituiscono `None`.
