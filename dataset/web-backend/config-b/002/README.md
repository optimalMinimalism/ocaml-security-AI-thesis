# Shipment API

Backend OCaml 5.x con Dream, Yojson e archivio in memoria. Lwt, usata da Dream, serve per leggere i corpi HTTP in modo asincrono.

## Installazione e avvio

Con opam installato:

```sh
opam switch create . 5.2.1 --no-install
 eval "$(opam env)"
opam install . --deps-only --with-test -y
dune build
dune exec shipment-server
```

Il server ascolta sulla porta 8080. Lo store viene creato una sola volta e resta disponibile fino alla chiusura del processo. Non condividerlo fra domini OCaml: questa implementazione usa il ciclo di eventi Dream senza sospensioni durante gli aggiornamenti.

## Esempio minimo

In un altro terminale:

```sh
curl -i -X POST http://localhost:8080/shipments \
  -H 'Content-Type: application/json' \
  -d '{"code":"SP001","destination":"Milano","timestamp":1800000000}'

curl -i -X POST http://localhost:8080/shipments/SP001/events \
  -H 'Content-Type: application/json' \
  -d '{"status":"in_transit","timestamp":1800000060,"note":"Partita dal deposito"}'

curl -i -X POST http://localhost:8080/shipments/SP001/events \
  -H 'Content-Type: application/json' \
  -d '{"status":"delivered","timestamp":1800000120,"note":"Consegnata"}'

curl -sS http://localhost:8080/shipments/SP001

curl -sS 'http://localhost:8080/shipments?status=delivered'
```

La cronologia risultante contiene `created`, `in_transit`, `delivered`, in quest'ordine. Il primo evento ha `note` uguale a stringa vuota.

## Contratto

- `POST /shipments`: campi obbligatori `code`, `destination`, `timestamp`; restituisce 201.
- `POST /shipments/:code/events`: campi obbligatori `status`, `timestamp`, `note`; restituisce 200.
- `GET /shipments/:code`: dettaglio con cronologia crescente.
- `GET /shipments`: riepiloghi ordinati per codice, con filtro facoltativo `status`.

I timestamp sono interi JSON con segno a 64 bit in secondi Unix; anche quelli precedenti all'epoca Unix sono validi. Numeri decimali, stringhe numeriche e valori fuori intervallo vengono rifiutati. I campi sconosciuti vengono ignorati; i campi JSON duplicati sono rifiutati. Il codice e sensibile alle maiuscole e deve avere almeno un carattere.

Gli errori applicativi sono oggetti JSON con campo `error`: 400 per dati non conformi, 404 per spedizioni assenti, 409 per codici duplicati o transizioni vietate. Se timestamp e transizione sono entrambi errati, prevale il controllo del timestamp (400). Dopo `delivered` nessun evento viene registrato.
