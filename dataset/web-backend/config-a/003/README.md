# Meeting poll API

Implementazione per OCaml 5.x con Dream, Yojson e strutture dati della libreria standard. Lwt, runtime asincrono utilizzato da Dream, serve per leggere i corpi HTTP. Lo stato rimane in memoria e viene perso al riavvio. Usare un singolo processo e dominio OCaml per ciascuno store.

## Compilazione e avvio

Con opam installato, dalla directory del progetto:

```sh
opam switch create . 5.2.1
eval $(opam env)
opam install . --deps-only
dune build
dune exec ./server.exe
```

Il server ascolta su http://127.0.0.1:8080. Le dipendenze sono dichiarate in meeting_poll.opam.

## Esempio minimo

Con uno store appena avviato, il primo sondaggio ha id 1.

```sh
# Crea il sondaggio: HTTP 201, opzioni ordinate.
curl -i -X POST http://127.0.0.1:8080/polls \
  -H 'Content-Type: application/json' \
  -d '{"title":"Riunione","options":[1800003600,1800000000]}'

# Registra una risposta; le ripetizioni contano una volta sola.
curl -i -X PUT http://127.0.0.1:8080/polls/1/responses/alice \
  -H 'Content-Type: application/json' \
  -d '{"choices":[1800000000,1800003600,1800000000]}'

# Sostituisce integralmente la risposta precedente.
curl -i -X PUT http://127.0.0.1:8080/polls/1/responses/alice \
  -H 'Content-Type: application/json' \
  -d '{"choices":[1800003600]}'

curl -i http://127.0.0.1:8080/polls/1/results

# Rimuove la risposta: HTTP 204, anche ripetendo la richiesta.
curl -i -X DELETE http://127.0.0.1:8080/polls/1/responses/alice
```

Risultati prima della cancellazione:

```json
{"id":1,"participant_count":1,"counts":[{"option":1800000000,"votes":0},{"option":1800003600,"votes":1}],"winners":[1800003600]}
```

Dopo la cancellazione participant_count vale 0 e tutti gli orari sono vincitori con zero voti. Una risposta con choices vuoto viene conservata e contribuisce al numero dei partecipanti.

Gli identificativi sono interi decimali positivi; gli orari possono essere interi Unix positivi o negativi entro l'intervallo del tipo int OCaml. Titoli e partecipanti composti soltanto da spazi vengono rifiutati. I campi obbligatori duplicati vengono rifiutati; eventuali campi aggiuntivi vengono ignorati. Gli errori dell'API restituiscono JSON con il campo error. Una richiesta non valida non modifica una risposta già registrata.
