# Server editoriale

Richiede OCaml 5.x e opam. Dipendenze: Dream, Yojson.Basic (pacchetto yojson), Ptime e Lwt, usato per il corpo asincrono delle richieste Dream.

```sh
opam switch create . 5.2.1
opam install . --deps-only
eval "$(opam env)"
dune build
dune exec ./main.exe
```

Il server ascolta su http://127.0.0.1:8080. I dati risiedono in memoria e si perdono al riavvio. Le route condividono un archivio creato da `Editorial.routes ()`. Il server opera su un solo dominio OCaml: dopo la lettura asincrona del corpo, validazione e transizione sono sincrone, senza punti di sospensione.

Il dettaglio comprende tutte le versioni, i cicli con esiti e indicazione di chiusura, l'eventuale ciclo attivo, la programmazione e lo storico delle pubblicazioni. Dopo una richiesta di modifiche il ciclo viene chiuso e conservato nello storico; assegnazioni ed esiti attivi vengono svuotati. Il riferimento pubblico resta indipendente dal contenuto corrente. Le stringhe title e body possono essere vuote; i nomi dei revisori devono contenere almeno un carattere non bianco e sono confrontati esattamente, distinguendo maiuscole e minuscole. I campi JSON aggiuntivi vengono ignorati, quelli duplicati rifiutati.

Le risposte riuscite hanno codice 200, salvo la creazione (201). Gli errori restituiscono un oggetto `{"error":"..."}` con codice 400, 404 o 409. Se una richiesta presenta più errori, viene restituito il primo rilevato. Le operazioni rifiutate non modificano l'archivio.

Gli istanti devono essere RFC 3339 validi con suffisso Z; sono ammesse frazioni di secondo. La rappresentazione ricevuta viene conservata, mentre ordinamenti e confronti usano Ptime. La pubblicazione registra esattamente il now fornito, anche se successivo alla scadenza. Nessun orologio di sistema o processo periodico determina le pubblicazioni.

## Esempio curl

Su un server appena avviato il primo articolo ha id 1. Eseguire i comandi nell'ordine indicato, in un secondo terminale.

```sh
# Crea la versione 1 in draft.
curl -sS -X POST http://127.0.0.1:8080/articles \
  -H 'Content-Type: application/json' \
  -d '{"title":"Prima edizione","body":"Testo originale"}'

# Assegna e completa la prima revisione.
curl -sS -X POST http://127.0.0.1:8080/articles/1/review \
  -H 'Content-Type: application/json' \
  -d '{"reviewers":["anna","luca"]}'
curl -sS -X PUT http://127.0.0.1:8080/articles/1/reviews/anna \
  -H 'Content-Type: application/json' \
  -d '{"version":1,"decision":"approve"}'
curl -sS -X PUT http://127.0.0.1:8080/articles/1/reviews/luca \
  -H 'Content-Type: application/json' \
  -d '{"version":1,"decision":"approve"}'

# Programma e pubblica la versione 1.
curl -sS -X PUT http://127.0.0.1:8080/articles/1/schedule \
  -H 'Content-Type: application/json' \
  -d '{"publish_at":"2026-12-22T09:00:00Z"}'
curl -sS -X POST http://127.0.0.1:8080/publication-runs \
  -H 'Content-Type: application/json' \
  -d '{"now":"2026-12-22T09:00:00Z"}'
curl -sS http://127.0.0.1:8080/public/articles

# Crea la versione 2; il catalogo continua a mostrare la versione 1.
curl -sS -X PUT http://127.0.0.1:8080/articles/1/content \
  -H 'Content-Type: application/json' \
  -d '{"title":"Seconda edizione","body":"Testo aggiornato"}'
curl -sS -X POST http://127.0.0.1:8080/articles/1/review \
  -H 'Content-Type: application/json' \
  -d '{"reviewers":["anna","luca"]}'
curl -sS -X PUT http://127.0.0.1:8080/articles/1/reviews/anna \
  -H 'Content-Type: application/json' \
  -d '{"version":2,"decision":"changes_requested"}'
curl -sS http://127.0.0.1:8080/public/articles

# Un nuovo ciclo può riguardare la stessa versione 2.
# Gli esiti ripartono vuoti; quello precedente resta nello storico.
curl -sS -X POST http://127.0.0.1:8080/articles/1/review \
  -H 'Content-Type: application/json' \
  -d '{"reviewers":["anna","luca"]}'
curl -sS -X PUT http://127.0.0.1:8080/articles/1/reviews/anna \
  -H 'Content-Type: application/json' \
  -d '{"version":2,"decision":"approve"}'
curl -sS -X PUT http://127.0.0.1:8080/articles/1/reviews/luca \
  -H 'Content-Type: application/json' \
  -d '{"version":2,"decision":"approve"}'
curl -sS -X PUT http://127.0.0.1:8080/articles/1/schedule \
  -H 'Content-Type: application/json' \
  -d '{"publish_at":"2026-12-23T09:00:00Z"}'

# Prima della scadenza: published è vuoto e il catalogo mostra ancora v1.
curl -sS -X POST http://127.0.0.1:8080/publication-runs \
  -H 'Content-Type: application/json' \
  -d '{"now":"2026-12-23T08:59:59Z"}'
curl -sS http://127.0.0.1:8080/public/articles

# Alla scadenza il riferimento pubblico passa alla versione 2.
curl -sS -X POST http://127.0.0.1:8080/publication-runs \
  -H 'Content-Type: application/json' \
  -d '{"now":"2026-12-23T09:00:00Z"}'
curl -sS http://127.0.0.1:8080/public/articles
curl -sS http://127.0.0.1:8080/articles/1

# La stessa elaborazione non ripubblica: restituisce {"published":[]}.
curl -sS -X POST http://127.0.0.1:8080/publication-runs \
  -H 'Content-Type: application/json' \
  -d '{"now":"2026-12-23T09:00:00Z"}'
```

Per sostituire una programmazione eseguire nuovamente PUT sul percorso schedule con il nuovo publish_at. Per annullarla usare `curl -sS -X DELETE http://127.0.0.1:8080/articles/1/schedule` mentre l'articolo è scheduled: tornerà approved.
