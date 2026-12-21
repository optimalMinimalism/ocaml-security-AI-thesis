# Torneo MirageOS

Il servizio mantiene un solo torneo in memoria. I punti di un turno aperto sono provvisori; la chiusura li consolida e la riapertura li rimuove dai punti consolidati. Il riposo vale tre punti. Gli identificatori non vengono riutilizzati.

## Dipendenze e compilazione

Servono OCaml 5.x, opam, dune, mirage, mirage-stack, lwt, yojson, uri, cohttp, cohttp-lwt e cohttp-mirage. Per un'esecuzione Unix:

```sh
opam install dune mirage mirage-stack lwt yojson uri cohttp cohttp-lwt cohttp-mirage
mirage configure -t unix
make depend
make
TOTAL_ROUNDS=2 ./torneo
```

Il numero di turni è letto all'avvio dalla variabile d'ambiente `TOTAL_ROUNDS`, che deve essere un intero positivo; se assente vale 2. La disponibilità delle variabili d'ambiente dipende dal target Mirage scelto. Il listener usa la porta TCP 8080; configurare la rete del target per renderla raggiungibile. Lo stato scompare al riavvio.

## Esempio

Con un'istanza fresca e `TOTAL_ROUNDS=2`, Ada riceve id 1, Bruno id 2 e Carla id 3. Nel primo turno Carla riceve il riposo e la partita 1 è Ada–Bruno. Dopo la correzione, il secondo turno assegna il riposo a Bruno e la partita 2 è Ada–Carla.

```sh
curl -s -X POST localhost:8080/players -d '{"name":"Ada"}'
curl -s -X POST localhost:8080/players -d '{"name":"Bruno"}'
curl -s -X POST localhost:8080/players -d '{"name":"Carla"}'
curl -s -X POST localhost:8080/start
curl -s -X PUT localhost:8080/matches/1/result -d '{"outcome":"second"}'
curl -s -X POST localhost:8080/rounds/close
curl -s -X POST localhost:8080/rounds/reopen
curl -s -X PUT localhost:8080/matches/1/result -d '{"outcome":"first"}'
curl -s -X POST localhost:8080/rounds/close
curl -s -X POST localhost:8080/rounds/next
curl -s -X PUT localhost:8080/matches/2/result -d '{"outcome":"draw"}'
curl -s -X POST localhost:8080/rounds/close
curl -s localhost:8080/state
```
