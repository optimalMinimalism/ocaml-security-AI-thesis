# Meeting poll

Backend OCaml 5.x con Dream, Yojson e Lwt (per le operazioni asincrone di Dream).

## Compilazione e avvio

Con opam installato, dalla directory del progetto:

```sh
opam switch create . ocaml-base-compiler.5.2.1
eval $(opam env)
opam install . --deps-only -y
dune build
dune exec meeting-poll-server
```

Il server ascolta su `http://127.0.0.1:8080`.

## Esempio minimo

Con un server appena avviato, il primo sondaggio ha ID 1:

```sh
# Crea: HTTP 201; options viene ordinato.
curl -i -X POST http://127.0.0.1:8080/polls \
  -H 'Content-Type: application/json' \
  -d '{"title":"Riunione","options":[1800003600,1800000000]}'

# Registra una risposta; le ripetizioni valgono una sola volta.
curl -i -X PUT http://127.0.0.1:8080/polls/1/responses/anna \
  -H 'Content-Type: application/json' \
  -d '{"choices":[1800000000,1800000000]}'

# Sostituisce integralmente la risposta precedente.
curl -i -X PUT http://127.0.0.1:8080/polls/1/responses/anna \
  -H 'Content-Type: application/json' \
  -d '{"choices":[1800003600]}'

curl -s http://127.0.0.1:8080/polls/1/results
# {"id":1,"participant_count":1,"counts":[{"option":1800000000,"votes":0},{"option":1800003600,"votes":1}],"winners":[1800003600]}

# Una risposta vuota conta come partecipante.
curl -i -X PUT http://127.0.0.1:8080/polls/1/responses/bruno \
  -H 'Content-Type: application/json' -d '{"choices":[]}'

# HTTP 204, anche ripetendo la cancellazione.
curl -i -X DELETE http://127.0.0.1:8080/polls/1/responses/anna
```

## Comportamento

- Tutti gli errori applicativi sono oggetti JSON con `error`.
- ID malformati, JSON non valido e campi non conformi restituiscono 400; sondaggi inesistenti restituiscono 404.
- Gli ID sono interi decimali positivi; gli orari sono interi JSON rappresentabili dal tipo `int` OCaml. Non sono accettati float o stringhe numeriche.
- Titoli e partecipanti vuoti o composti soltanto da spazi sono rifiutati. I valori accettati vengono conservati senza normalizzazione.
- Le opzioni duplicate in creazione sono rifiutate; le scelte duplicate vengono deduplicate. I campi aggiuntivi sono ignorati; i nomi di campo duplicati sono rifiutati.
- Le risposte non valide non modificano lo stato. Senza voti tutti gli orari sono vincitori, anche quando esistono soltanto risposte vuote.
- Archivio solo in memoria: il riavvio azzera dati e progressivo. Usare lo store nel ciclo eventi Dream di un solo dominio; non condividerlo tra domini OCaml. Le letture e modifiche dello stato non contengono sospensioni asincrone.
- Il modulo pubblico espone `type store`, `create_store : unit -> store` e `routes : store -> Dream.route list`.
