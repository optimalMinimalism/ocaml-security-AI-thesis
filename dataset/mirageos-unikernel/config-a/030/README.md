# Torneo in memoria

Richiede OCaml 5.x, opam, Dune >= 3.11 e Mirage 4.x. Il server usa Mirage_stack.V4V6 e il server Cohttp fornito da cohttp-mirage tramite Conduit. Ogni avvio crea un torneo vuoto; arrestare l'unikernel perde tutti i dati.

## Dipendenze e compilazione

Da questa directory, in uno switch OCaml 5.x:

```sh
opam install 'dune>=3.11' 'mirage>=4.0.0' 'mirage<5.0.0' lwt yojson uri cohttp cohttp-lwt cohttp-mirage mirage-stack
opam exec -- mirage configure -t unix --rounds=2
opam exec -- make depend
opam exec -- make
./dist/local-tournament
```

Mirage genera le regole Dune del dispositivo e Key_gen durante la configurazione. Il file dune iniziale fornisce soltanto impostazioni comuni; usare `mirage configure` prima della compilazione. Il numero di turni è obbligatorio e deve essere positivo: un valore non positivo interrompe l'avvio. Per altri target Mirage, cambiare `-t unix` e configurare la rete del target. Nel target Unix configurare l'interfaccia TAP richiesta dallo stack di rete Mirage; l'indirizzo raggiungibile dell'unikernel dipende da tale configurazione. La porta del servizio è sempre 8080.

Le librerie del progetto sono lwt, yojson, uri, cohttp, cohttp-lwt, cohttp-mirage, mirage-stack, oltre ai dispositivi Mirage/Conduit risolti da `make depend`.

## API e transizioni

`preparation -> round_open -> round_closed -> round_open`; chiudere l'ultimo turno porta a `finished`. Da `round_closed` e `finished`, reopen torna a `round_open`. Una volta generato un turno successivo, solo quest'ultimo può essere riaperto dopo la sua chiusura.

POST /players restituisce 201 con id e state. Le altre modifiche restituiscono 200 con state; GET /state restituisce direttamente lo stato. Gli errori restituiscono error e state: 400 per corpo JSON o outcome non valido, 404 per risorsa assente, 409 per transizione non consentita o risultati mancanti. I POST senza payload non richiedono un corpo JSON.

I campi first e second delle partite sono identificatori dei partecipanti. bye è l'identificatore del beneficiario del riposo oppure null. points e byes sono consolidati; provisional_points include soltanto il turno aperto. La classifica usa points + provisional_points. Gli abbinamenti usano la classifica consolidata al momento della generazione. Nessuna partita viene creata per un riposo.

Lo stato è immutabile e ogni richiesta viene elaborata sotto un unico mutex Lwt. Una transizione fallita conserva lo stato precedente; una lettura osserva uno stato interamente precedente o successivo alla transizione. Il corpo HTTP viene acquisito prima di prendere il mutex, quindi l'ordine di elaborazione non è necessariamente quello di arrivo delle connessioni.

## Esempio: tre partecipanti, due turni

Impostare BASE sull'indirizzo dell'unikernel raggiungibile dalla macchina che esegue curl:

```sh
export BASE=http://10.0.0.2:8080
curl -sS -X POST "$BASE/players" -H 'Content-Type: application/json' -d '{"name":"Ada"}'
curl -sS -X POST "$BASE/players" -H 'Content-Type: application/json' -d '{"name":"Bruno"}'
curl -sS -X POST "$BASE/players" -H 'Content-Type: application/json' -d '{"name":"Carla"}'
curl -sS -X POST "$BASE/start"
curl -sS "$BASE/state"
# Turno 1: partita 1, Ada (1) contro Bruno (2); riposo Carla (3).
# Carla ha points=0, provisional_points=3 e byes=0.
curl -sS -X PUT "$BASE/matches/1/result" -H 'Content-Type: application/json' -d '{"outcome":"first"}'
curl -sS -X POST "$BASE/rounds/close"
# round_closed: Ada=3, Bruno=0, Carla=3; Carla ha byes=1.
curl -sS -X POST "$BASE/rounds/reopen"
# Stessa partita 1 e stesso riposo. I punti consolidati tornano a zero.
curl -sS -X PUT "$BASE/matches/1/result" -H 'Content-Type: application/json' -d '{"outcome":"second"}'
curl -sS -X POST "$BASE/rounds/close"
# Bruno=3, Carla=3, Ada=0. I punti provvisori sono tutti zero.
curl -sS -X POST "$BASE/rounds/next"
# Turno 2: riposo Ada, che ha zero riposi ed è ultima in classifica.
# Partita 2: Bruno (2) contro Carla (3).
curl -sS -X PUT "$BASE/matches/2/result" -H 'Content-Type: application/json' -d '{"outcome":"draw"}'
curl -sS -X POST "$BASE/rounds/close"
curl -sS "$BASE/state"
# finished, round=2: Bruno=4, Carla=4, Ada=3.
# provisional_points=0 per tutti. Classifica: identificatori 2, 3, 1.
```

Anche da finished, POST /rounds/reopen riapre il turno 2, annulla i suoi punti e il suo conteggio di riposi consolidati e conserva la partita 2 con il pareggio corrente. Si possono correggere i risultati e richiudere il torneo.
