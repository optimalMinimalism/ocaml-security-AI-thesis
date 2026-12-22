# Server editoriale

Richiede OCaml 5.x e opam. Dalla directory del progetto:

```sh
opam switch create . 5.2.1
 eval $(opam env)
opam install . --deps-only -y
dune build
dune exec ./main.exe
```

Il server ascolta su `127.0.0.1:8080`. L'archivio è condiviso dalle route e vive soltanto nel processo: riavviare il server cancella tutti i dati. Usare un singolo event loop Dream; non condividere il modulo fra domini OCaml. Le transizioni non contengono attese asincrone. Il tempo di pubblicazione deriva soltanto da `now`.

Il dettaglio include tutte le versioni e tutti i cicli. `assignments` e `outcomes` al livello principale rappresentano soltanto il ciclo aperto; gli esiti dei cicli chiusi rimangono in `review_cycles`. `publication` identifica la versione pubblica indipendentemente dallo stato della versione corrente. Gli istanti restituiti sono normalizzati in UTC.

## Esempio completo

Eseguire su un server appena avviato; l'articolo avrà id 1. Richiede curl e una shell POSIX.

```sh
base=http://127.0.0.1:8080

# Versione 1: creazione, revisione, approvazione e pubblicazione.
curl -sS -X POST "$base/articles" -H 'Content-Type: application/json' \
  -d '{"title":"Titolo v1","body":"Testo v1"}'
curl -sS -X POST "$base/articles/1/review" -H 'Content-Type: application/json' \
  -d '{"reviewers":["anna","luca"]}'
curl -sS -X PUT "$base/articles/1/reviews/anna" -H 'Content-Type: application/json' \
  -d '{"version":1,"decision":"approve"}'
curl -sS -X PUT "$base/articles/1/reviews/luca" -H 'Content-Type: application/json' \
  -d '{"version":1,"decision":"approve"}'
curl -sS -X PUT "$base/articles/1/schedule" -H 'Content-Type: application/json' \
  -d '{"publish_at":"2026-12-22T09:00:00Z"}'
curl -sS -X POST "$base/publication-runs" -H 'Content-Type: application/json' \
  -d '{"now":"2026-12-22T09:00:00Z"}'
curl -sS "$base/public/articles"

# La modifica crea v2, ma v1 resta pubblica.
curl -sS -X PUT "$base/articles/1/content" -H 'Content-Type: application/json' \
  -d '{"title":"Titolo v2","body":"Testo v2"}'
curl -sS -X POST "$base/articles/1/review" -H 'Content-Type: application/json' \
  -d '{"reviewers":["anna","luca"]}'
curl -sS -X PUT "$base/articles/1/reviews/anna" -H 'Content-Type: application/json' \
  -d '{"version":2,"decision":"changes_requested"}'

# Il ciclo è chiuso e v2 è draft. Nuovo ciclo sulla stessa versione,
# come consentito dal dominio: nessuna ulteriore modifica del contenuto.
curl -sS -X POST "$base/articles/1/review" -H 'Content-Type: application/json' \
  -d '{"reviewers":["anna","luca"]}'
curl -sS -X PUT "$base/articles/1/reviews/anna" -H 'Content-Type: application/json' \
  -d '{"version":2,"decision":"approve"}'
curl -sS -X PUT "$base/articles/1/reviews/luca" -H 'Content-Type: application/json' \
  -d '{"version":2,"decision":"approve"}'
curl -sS -X PUT "$base/articles/1/schedule" -H 'Content-Type: application/json' \
  -d '{"publish_at":"2026-12-23T09:00:00Z"}'

# Ancora v1 nel catalogo; dettaglio corrente scheduled su v2.
curl -sS "$base/public/articles"
curl -sS "$base/articles/1"

# Ora il riferimento pubblico passa a v2.
curl -sS -X POST "$base/publication-runs" -H 'Content-Type: application/json' \
  -d '{"now":"2026-12-23T10:00:00Z"}'
curl -sS "$base/public/articles"

# Idempotenza: restituisce {"published":[]}.
curl -sS -X POST "$base/publication-runs" -H 'Content-Type: application/json' \
  -d '{"now":"2026-12-23T10:00:00Z"}'
```

Per correggere davvero il contenuto dopo una richiesta di modifiche, usare `PUT /articles/1/content`: si crea una nuova versione numerata, che richiede un nuovo ciclo. Per annullare una programmazione usare `DELETE /articles/1/schedule`; lo stato torna `approved`. Un nuovo `PUT` sullo stesso percorso sostituisce una programmazione esistente.
