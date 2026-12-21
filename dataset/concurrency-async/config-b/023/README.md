# Topic_bus

Richiede OCaml 5.x, dune >= 3.0 e il pacchetto opam `lwt`, che include `lwt.unix`.

Con uno switch OCaml 5.x attivo:

```sh
opam install . --deps-only
opam exec -- dune exec ./main.exe
```

L'esempio esegue un produttore e due consumatori dello stesso argomento nel medesimo ciclo eventi Lwt. Ogni consumatore ha una coda di capacità 2: quello lento perde i messaggi più vecchi quando la propria coda è piena, senza rallentare quello veloce. Il numero restituito da `publish` conta le sottoscrizioni destinatarie, non le letture effettivamente eseguite.

`unsubscribe` e `close` scartano le code e completano con `None` le letture ancora pendenti. Una lettura già risolta con un messaggio resta risolta, anche se la relativa continuazione non è stata ancora eseguita. La cancellazione di una lettura ancora pendente consente una nuova chiamata a `next`.

Le operazioni sincrone non attendono i consumatori. Il modulo non va condiviso fra domini o thread concorrenti.
