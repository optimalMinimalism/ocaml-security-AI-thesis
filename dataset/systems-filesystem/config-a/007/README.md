# log_rotate

Dipendenze: OCaml 5.x, Dune 3.x, yojson e la libreria unix distribuita con OCaml. Per esempio: `opam install dune yojson`.

Compilazione: `dune build`. Anteprima: `dune exec ./log_rotate.exe -- --preview config.json`. Esecuzione: `dune exec ./log_rotate.exe -- --run config.json`. Il codice di uscita è 1 se almeno un log presenta un errore o la configurazione non è valida, altrimenti 0.

Esempio: con directory `/tmp/log-example` già esistente, creare `service.log` contenente `abc` e `service.log.1` contenente `precedente`. Usare un file `config.json` con:

```json
{"logs":["/tmp/log-example/service.log"],"threshold_bytes":3,"retention":2}
```

Dopo `--run`, `service.log` è vuoto, `service.log.1` contiene `abc` e `service.log.2` contiene `precedente`. L'anteprima elenca le stesse operazioni senza eseguirle. Le operazioni sono ordinate nell'ordine di esecuzione; in caso di errore vengono riportate quelle completate.
