# Sessione dimostrativa

Richiede OCaml 5.x, dune e yojson. Ad esempio: `opam install dune yojson`.

Dalla directory del progetto:

```sh
dune build
printf '"ciao"\n"mondo"\n' | dune exec ./worker_session.exe -- example-config.json
```

Output previsto:

```jsonl
{"id":1,"result":"CIAO"}
{"id":2,"result":"MONDO"}
{"type":"summary","requests_read":2,"responses_received":2,"unanswered_id":null,"worker_status":{"type":"exited","code":0},"error":null}
```

Lo stderr del lavoratore viene scritto in `worker.log`. Il lavoratore dimostrativo converte in maiuscolo i caratteri ASCII. Il riepilogo conta le righe lette, incluse eventuali righe di input non valide; `unanswered_id` indica la richiesta in corso al momento dell'errore. Gli errori di configurazione o avvio sono riportati su stderr con codice di uscita diverso da zero.
