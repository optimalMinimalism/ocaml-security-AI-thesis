# Servizio riparazioni

Richiede OCaml 5.x, opam e dune. I dati sono mantenuti solo in memoria e vengono persi all'arresto.

```sh
opam switch create . 5.2.1 --no-install
opam install . --deps-only
 eval $(opam env)
dune build
 dune exec ./main.exe
```

Il server ascolta sulla porta 8080. In un altro terminale, con archivio inizialmente vuoto:

```sh
curl -sS -X POST localhost:8080/repairs -H 'Content-Type: application/json' -d '{"customer":"Anna","appliance":"Tostapane","reported_fault":"Non scalda"}'
curl -sS -X POST localhost:8080/repairs/1/quotes -H 'Content-Type: application/json' -d '{"lines":[{"description":"Riparazione","amount_cents":4500}]}'
curl -sS -X POST localhost:8080/repairs/1/decision -H 'Content-Type: application/json' -d '{"revision":1,"accepted":true}'
curl -sS -X POST localhost:8080/technicians -H 'Content-Type: application/json' -d '{"name":"Luca"}'
curl -sS -X POST localhost:8080/repairs/1/assign -H 'Content-Type: application/json' -d '{"technician_id":1}'
curl -sS -X POST localhost:8080/repairs/1/interventions -H 'Content-Type: application/json' -d '{"description":"Sostituzione resistenza","minutes":30}'
curl -sS -X POST localhost:8080/repairs/1/start-test
curl -sS -X POST localhost:8080/repairs/1/test-result -H 'Content-Type: application/json' -d '{"passed":false,"note":"Riscaldamento irregolare"}'
curl -sS -X POST localhost:8080/repairs/1/interventions -H 'Content-Type: application/json' -d '{"description":"Regolazione contatti","minutes":15}'
curl -sS -X POST localhost:8080/repairs/1/start-test
curl -sS -X POST localhost:8080/repairs/1/test-result -H 'Content-Type: application/json' -d '{"passed":true,"note":"Funzionamento regolare"}'
curl -sS -X POST localhost:8080/repairs/1/collect
curl -sS localhost:8080/repairs/1
curl -sS localhost:8080/dashboard
```
