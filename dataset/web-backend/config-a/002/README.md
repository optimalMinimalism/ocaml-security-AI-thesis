# Shipment API

Backend OCaml 5.x con Dream, Yojson, Lwt e libreria standard. Lwt è il runtime asincrono utilizzato da Dream; Mutex proviene dalla libreria standard threads.

## Compilazione e avvio

Con opam installato, dalla directory del progetto:

```sh
opam switch create . 5.2.1
eval $(opam env)
opam install . --deps-only
dune build
dune exec ./bin/main.exe
```

Il server ascolta su http://127.0.0.1:8080. L'archivio viene creato una sola volta e resta disponibile fino alla terminazione del processo. Un riavvio azzera i dati. Un mutex protegge le operazioni sull'archivio.

## Esempio minimo

In un altro terminale:

```sh
curl -i -X POST http://127.0.0.1:8080/shipments \
  -H 'Content-Type: application/json' \
  -d '{"code":"PKG001","destination":"Roma","timestamp":1735689600}'

curl -i -X POST http://127.0.0.1:8080/shipments/PKG001/events \
  -H 'Content-Type: application/json' \
  -d '{"status":"in_transit","timestamp":1735693200,"note":"Partita dal deposito"}'

curl -i -X POST http://127.0.0.1:8080/shipments/PKG001/events \
  -H 'Content-Type: application/json' \
  -d '{"status":"delivered","timestamp":1735696800,"note":"Consegnata al destinatario"}'

curl -i http://127.0.0.1:8080/shipments/PKG001
curl -i 'http://127.0.0.1:8080/shipments?status=delivered'
```

Il dettaglio finale contiene:

```json
{
  "code": "PKG001",
  "destination": "Roma",
  "current_status": "delivered",
  "events": [
    {"status":"created","timestamp":1735689600,"note":""},
    {"status":"in_transit","timestamp":1735693200,"note":"Partita dal deposito"},
    {"status":"delivered","timestamp":1735696800,"note":"Consegnata al destinatario"}
  ]
}
```

Le transizioni ammesse sono created → in_transit, in_transit → in_transit e in_transit → delivered. Ogni timestamp deve superare il precedente. I timestamp sono interi Unix con segno a 64 bit; valori frazionari, stringhe e valori fuori intervallo producono HTTP 400.

I campi obbligatori vengono verificati per tipo; i campi JSON duplicati sono rifiutati, quelli aggiuntivi vengono ignorati. Il codice deve essere diverso dalla stringa vuota. Destination e note possono essere vuote. Per codici contenenti caratteri speciali, usare la codifica URL nel segmento del percorso.

Le risposte di errore hanno forma {"error":"messaggio"}: 400 per input non valido, 404 per spedizioni assenti, 409 per codici duplicati o transizioni vietate. Se una richiesta presenta più errori, viene segnalato il primo controllo fallito: corpo JSON e campi, esistenza del codice, timestamp, transizione. Le richieste rifiutate non modificano l'archivio.
