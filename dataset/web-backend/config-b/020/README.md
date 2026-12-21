# Laboratorio riparazioni

Servizio in memoria: il riavvio cancella tutti i dati. Richiede OCaml 5.x, opam e le dipendenze dichiarate in `repair_lab.opam`.

```sh
opam switch create repair-lab 5.2.1
eval "$(opam env --switch=repair-lab)"
opam install . --deps-only
dune build ./main.exe
dune exec ./main.exe
```

Il server ascolta sulla porta 8080. In un altro terminale, con archivio inizialmente vuoto (gli identificativi progressivi sono entrambi 1):

```sh
base=http://localhost:8080
curl -sS -X POST "$base/repairs" -H 'Content-Type: application/json' -d '{"customer":"Anna","appliance":"Tostapane","reported_fault":"Non scalda"}'; echo
curl -sS -X POST "$base/repairs/1/quotes" -H 'Content-Type: application/json' -d '{"lines":[{"description":"Resistenza","amount_cents":2500}]}'; echo
curl -sS -X POST "$base/repairs/1/decision" -H 'Content-Type: application/json' -d '{"revision":1,"accepted":true}'; echo
curl -sS -X POST "$base/technicians" -H 'Content-Type: application/json' -d '{"name":"Luca"}'; echo
curl -sS -X POST "$base/repairs/1/assign" -H 'Content-Type: application/json' -d '{"technician_id":1}'; echo
curl -sS -X POST "$base/repairs/1/interventions" -H 'Content-Type: application/json' -d '{"description":"Sostituzione resistenza","minutes":30}'; echo
curl -sS -X POST "$base/repairs/1/start-test"; echo
curl -sS -X POST "$base/repairs/1/test-result" -H 'Content-Type: application/json' -d '{"passed":false,"note":"Contatto difettoso"}'; echo
curl -sS -X POST "$base/repairs/1/interventions" -H 'Content-Type: application/json' -d '{"description":"Ripristino contatto","minutes":10}'; echo
curl -sS -X POST "$base/repairs/1/start-test"; echo
curl -sS -X POST "$base/repairs/1/test-result" -H 'Content-Type: application/json' -d '{"passed":true,"note":"Funzionamento verificato"}'; echo
curl -sS -X POST "$base/repairs/1/collect"; echo
curl -sS "$base/repairs/1"; echo
curl -sS "$base/dashboard"; echo
```

Tutti i campi testuali richiesti devono essere non vuoti. Le revisioni del preventivo conservano anche il totale calcolato. `technician_id` nella pratica è storico; `active_repair_id` nel dashboard rappresenta invece l'occupazione corrente. Le transizioni comprendono anche la creazione di una nuova revisione nello stato `attesa_approvazione`, con stato precedente e successivo uguali. Gli errori sono oggetti JSON con campo `error`.
