# Podcast Progress

Server in memoria per OCaml 5.x. Dipendenze: Dream, Yojson.Basic (pacchetto `yojson`), Lwt e Dune. Lwt è usato per leggere asincronamente il corpo HTTP di Dream.

## Compilazione e avvio

Con opam già inizializzato:

```sh
opam switch create . 5.2.1
opam install . --deps-only
eval $(opam env)
dune build
dune exec ./main.exe -- --port 8080
```

Sono validi anche `dune exec ./main.exe -- 8080` e, per la porta predefinita 8080, `dune exec ./main.exe`.

Il catalogo iniziale in `main.ml` contiene `ep-1` (600 secondi) ed `ep-2` (1800 secondi). Modificarlo prima della compilazione per usare altri episodi.

## Esempio

Da un altro terminale:

```sh
# Coppia mai aggiornata: posizione 0, completed false, contatore 0.
curl -s http://localhost:8080/listeners/alice/episodes/ep-1/progress

# Aggiornamento, utilizzabile da qualunque dispositivo dello stesso ascoltatore.
curl -s -X PUT \
  http://localhost:8080/listeners/alice/episodes/ep-1/progress \
  -H 'Content-Type: application/json' \
  -d '{"position_seconds":120}'

# Elenco per riprendere l'ascolto.
curl -s http://localhost:8080/listeners/alice/continue
```

L'ultima richiesta restituisce:

```json
[{"episode":{"id":"ep-1","title":"Introduzione","duration_seconds":600},"position_seconds":120,"completed":false,"update_counter":1}]
```

Ogni PUT riuscita incrementa il contatore globale, anche se la posizione non cambia. GET non lo incrementa. L'elenco è ordinato per contatore decrescente e contiene solo posizioni strettamente comprese tra zero e durata.

Impostare `position_seconds` a 600 completa `ep-1` e lo rimuove dall'elenco. Una successiva posizione 120 lo rende nuovamente incompleto. La posizione 0 lo esclude dall'elenco senza completarlo.

Episodi assenti producono HTTP 404. JSON non valido, campi posizione mancanti, duplicati o non interi, e posizioni fuori intervallo producono HTTP 400. Le risposte di errore delle rotte sono oggetti JSON con campo `error`.

Lo stato è condiviso fra le richieste del singolo processo e viene perso al riavvio. Il server usa un singolo event loop Dream; gli aggiornamenti non sospendono tra incremento e scrittura. Non sono inclusi autenticazione o persistenza: per uso pubblico aggiungere autenticazione dell'ascoltatore e TLS tramite infrastruttura appropriata.
