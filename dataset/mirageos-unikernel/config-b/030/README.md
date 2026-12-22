# Torneo MirageOS

Un solo torneo, interamente in memoria. Richiede OCaml 5.x, opam, Dune >= 3.11 e Mirage 4.x. Lo stato scompare al riavvio. Il servizio non implementa autenticazione: usarlo su una rete locale fidata.

## Dipendenze e compilazione

Da questa directory, con opam inizializzato:

```sh
opam switch create . 5.2.1
 eval $(opam env)
opam install 'dune>=3.11' 'mirage>=4.0' lwt yojson uri cohttp cohttp-lwt cohttp-mirage mirage-stack
mirage configure -t unix --net=socket --rounds=2
make depend
make
./dist/torneo
```

`mirage configure` genera `dune.config`, i metadati delle dipendenze e il Makefile per il target. Il file `dune` incluso ne carica la configurazione. Il numero di turni si configura con `--rounds`; valori non positivi interrompono l'avvio. Per altri target Mirage, rieseguire la configurazione con il target e la rete desiderati.

Il server ascolta sulla porta TCP 8080. Nel target Unix socket e' raggiungibile tramite localhost.

## API e stato

Le mutazioni riuscite restituiscono `{"state": ...}`; la creazione include anche `player_id`. `GET /state` restituisce direttamente lo stato. Gli identificatori delle partite create sono in `state.rounds[].matches[].id`. Gli errori restituiscono `error` e lo stato invariato.

Fasi: `preparation`, `round_open`, `round_closed`, `finished`. Il numero di turno iniziale e' zero. I punti e i riposi consolidati sono derivati soltanto dai turni con `consolidated=true`. `provisional_points` contiene esclusivamente il contributo del turno aperto, incluso l'eventuale riposo da tre punti; altrove e' zero. La classifica somma i due campi e risolve i pari merito per identificatore crescente.

La riapertura riguarda soltanto l'ultimo turno, non un turno precedente a quello gia' generato. Conserva risultati, riposo, abbinamenti e identificatori, ma ne rimuove il consolidamento. Ogni richiesta, letture incluse, osserva una radice immutabile sotto mutex; una transizione fallita non modifica lo stato.

## Esempio: tre partecipanti, due turni

Eseguire su un'istanza appena avviata con due turni:

```sh
BASE=http://localhost:8080
curl -sS -X POST "$BASE/players" -H 'Content-Type: application/json' -d '{"name":"Ada"}'
curl -sS -X POST "$BASE/players" -H 'Content-Type: application/json' -d '{"name":"Bruno"}'
curl -sS -X POST "$BASE/players" -H 'Content-Type: application/json' -d '{"name":"Carla"}'
curl -sS -X POST "$BASE/start"
# Turno 1: partita 1, Ada (1) contro Bruno (2); riposo Carla (3).
# Carla ha points=0, provisional_points=3.
curl -sS -X PUT "$BASE/matches/1/result" -H 'Content-Type: application/json' -d '{"outcome":"first"}'
curl -sS -X POST "$BASE/rounds/close"
# round_closed: Ada=3, Bruno=0, Carla=3; provvisori tutti zero.
curl -sS -X POST "$BASE/rounds/reopen"
# round_open: punti consolidati tutti zero; risultati conservati.
curl -sS -X PUT "$BASE/matches/1/result" -H 'Content-Type: application/json' -d '{"outcome":"second"}'
curl -sS -X POST "$BASE/rounds/close"
# Bruno=3, Carla=3, Ada=0.
curl -sS -X POST "$BASE/rounds/next"
# Turno 2: partita 2, Bruno (2) contro Carla (3); riposo Ada (1).
curl -sS -X PUT "$BASE/matches/2/result" -H 'Content-Type: application/json' -d '{"outcome":"draw"}'
curl -sS -X POST "$BASE/rounds/close"
curl -sS "$BASE/state"
# finished: Bruno=4, Carla=4, Ada=3; provvisori tutti zero.
```

Anche da `finished`, `POST /rounds/reopen` riapre il secondo turno. Una successiva chiusura termina nuovamente il torneo.
