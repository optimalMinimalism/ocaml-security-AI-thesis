# Bus_scheduler

Richiede OCaml 5.x e Dune >= 3.0. Nessuna libreria esterna: soltanto la libreria standard OCaml. Dune è lo strumento di compilazione.

```sh
dune build
dune exec ./example.exe
```

L'esempio avvia `occupante` al tempo 0; cancella `annullabile` al tempo 2; `urgente` scade al tempo 3 mentre il bus è occupato; `successiva` parte al tempo 10 e termina al tempo 12.

API persistente: `create ()`, `step stato comando`, `snapshot stato`. Conservare lo stato restituito da ogni `step` riuscito. In caso di errore, lo stato precedente resta invariato. Gli identificatori rimangono riservati anche dopo cancellazione, scadenza o completamento.

La coda dello snapshot include le richieste con rilascio futuro, in ordine di inserimento. Una richiesta fattibile al rilascio scade a `deadline - duration + 1`; una già impossibile scade al rilascio. Il completamento esattamente al termine è valido. Il tempo avanza saltando tra eventi, senza attese reali né iterazioni per ogni microsecondo.

La selezione usa priorità crescente, termine crescente e inserimento stabile. Il modulo non interrompe le transazioni attive. Ogni comando elabora prima gli eventi autonomi, inclusi quelli al suo timestamp: una richiesta già avviata o scaduta a quell'istante non è più cancellabile.
