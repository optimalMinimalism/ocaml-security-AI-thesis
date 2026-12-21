# Esempio

Richiede OCaml 5.x, dune e yojson. Dalla directory del progetto:

```sh
dune build
printf '"ciao"\n"mondo"\n' | dune exec ./worker_session.exe -- config.json
```

Output atteso:

```jsonl
{"id":1,"result":"CIAO"}
{"id":2,"result":"MONDO"}
{"type":"summary","requests_read":2,"responses_received":2,"unanswered_id":null,"worker_status":{"exited":0},"error":null}
```

Il lavoratore dimostrativo converte in maiuscolo i caratteri ASCII. Il percorso del programma nella configurazione è relativo alla directory da cui viene avviata la sessione.
