# Podcast progress

Server in memoria per OCaml 5.x. Il catalogo iniziale è definito in `main.ml`; `Progress.set_catalog` lo valida e sostituisce, azzerando anche i progressi. Tutti i dati si perdono all'arresto del processo.

## Dipendenze e avvio

Con opam e uno switch OCaml 5.x:

```sh
opam install dune dream yojson
dune build
dune exec ./main.exe -- 8080
```

La porta è opzionale e predefinita a 8080. Il catalogo di esempio contiene `ep1` (1800 secondi) ed `ep2` (2400 secondi).

## Esempio

In un altro terminale:

```sh
curl -s -X PUT http://localhost:8080/listeners/alice/episodes/ep1/progress \
  -H 'Content-Type: application/json' \
  -d '{"position_seconds":120}'
curl -s http://localhost:8080/listeners/alice/episodes/ep1/progress
curl -s http://localhost:8080/listeners/alice/continue
```

Il primo e il secondo comando restituiscono un oggetto con `episode`, `position_seconds`, `completed` e `update_counter`; il terzo restituisce un array di tali oggetti, ordinato dal più recente. Una coppia mai aggiornata ha contatore 0. Le PUT valide incrementano il contatore globale anche se la posizione non cambia. I corpi JSON non validi restituiscono 400; gli episodi inesistenti restituiscono 404.
