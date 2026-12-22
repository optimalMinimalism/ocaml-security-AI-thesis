# Progresso di ascolto dei podcast

Server OCaml 5.x con Dream, Yojson.Basic e stato in memoria. Lwt, usata da Dream, serve a leggere il corpo HTTP in modo asincrono. Il catalogo iniziale è definito in `main.ml`: `ep-1` dura 600 secondi e `ep-2` dura 1800 secondi.

## Dipendenze e avvio

Con opam installato, dalla directory del progetto:

```sh
opam switch create . 5.2.1
eval $(opam env)
opam install . --deps-only
dune build
dune exec ./main.exe
```

La porta predefinita è 8080. Per sceglierne un'altra:

```sh
dune exec ./main.exe -- --port 9090
```

## Esempio minimo

Con il server in esecuzione sulla porta 8080, da un altro terminale:

```sh
# Coppia mai aggiornata: posizione 0, completed false, contatore 0.
curl -sS http://localhost:8080/listeners/alice/episodes/ep-1/progress

# Aggiornamento da un primo dispositivo.
curl -sS -X PUT \
  http://localhost:8080/listeners/alice/episodes/ep-1/progress \
  -H 'Content-Type: application/json' \
  -d '{"position_seconds":120}'

# Lettura da qualsiasi altro dispositivo con lo stesso listener.
curl -sS http://localhost:8080/listeners/alice/episodes/ep-1/progress

# Elenco degli episodi da riprendere.
curl -sS http://localhost:8080/listeners/alice/continue
```

Dopo il primo PUT, la risposta GET è:

```json
{"episode":{"id":"ep-1","title":"Introduzione ai podcast","duration_seconds":600},"position_seconds":120,"completed":false,"update_counter":1}
```

La risposta di `continue` è:

```json
[{"episode":{"id":"ep-1","title":"Introduzione ai podcast","duration_seconds":600},"position_seconds":120,"completed":false,"update_counter":1}]
```

Altri casi:

```sh
# Completa l'episodio: completed true, contatore 2; continue diventa [].
curl -sS -X PUT \
  http://localhost:8080/listeners/alice/episodes/ep-1/progress \
  -H 'Content-Type: application/json' \
  -d '{"position_seconds":600}'

# Riporta l'episodio tra quelli da riprendere: completed false, contatore 3.
curl -sS -X PUT \
  http://localhost:8080/listeners/alice/episodes/ep-1/progress \
  -H 'Content-Type: application/json' \
  -d '{"position_seconds":90}'

# HTTP 400: posizione oltre la durata.
curl -i -X PUT \
  http://localhost:8080/listeners/alice/episodes/ep-1/progress \
  -H 'Content-Type: application/json' \
  -d '{"position_seconds":601}'

# HTTP 404: episodio assente.
curl -i http://localhost:8080/listeners/alice/episodes/inesistente/progress
```

Ogni PUT riuscita sostituisce la posizione e incrementa il contatore globale, anche quando la posizione è identica alla precedente. Le richieste rifiutate non modificano lo stato. `continue` restituisce un array ordinato per contatore decrescente e include solo posizioni strettamente comprese tra zero e la durata.

Il server usa un singolo processo con il ciclo eventi Lwt di Dream. Lo stato non viene condiviso tra processi e si perde al riavvio. Gli identificativi listener sono parametri applicativi: questo esempio non implementa autenticazione.
