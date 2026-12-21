# Torneo locale MirageOS

Il servizio mantiene un solo torneo in memoria, senza persistenza. Il numero di turni è il valore intero positivo `total_rounds` all'inizio di `unikernel.ml`: modificarlo prima della compilazione. Il valore fornito è 2. Il server ascolta sulla porta TCP 8080.

## Dipendenze e compilazione

Servono OCaml 5.x, opam, Dune, MirageOS, Lwt, Yojson, Uri, Cohttp, cohttp-mirage e mirage-stack. Per il target Unix, in uno switch opam OCaml 5.x:

```sh
opam install mirage dune lwt yojson uri cohttp cohttp-mirage mirage-stack
mirage configure -t unix
make depend
make
sudo ./dist/tournament
```

La configurazione di rete del target Mirage dipende dall'ambiente: predisporre l'interfaccia e gli indirizzi necessari affinché la porta 8080 dell'unikernel sia raggiungibile. Sostituire `HOST` negli esempi con il suo indirizzo. `mirage configure` genera i file Dune e di build specifici del target; usare `make` dopo la configurazione.

## Esempio

Con un'istanza appena avviata e `total_rounds = 2`:

```sh
export API=http://HOST:8080
curl -sS -X POST "$API/players" -H 'Content-Type: application/json' -d '{"name":"Ada"}'
curl -sS -X POST "$API/players" -H 'Content-Type: application/json' -d '{"name":"Bruno"}'
curl -sS -X POST "$API/players" -H 'Content-Type: application/json' -d '{"name":"Carla"}'
curl -sS -X POST "$API/start"
# Turno 1: riposo a Carla (id 3), partita 1: Ada contro Bruno.
curl -sS -X PUT "$API/matches/1/result" -H 'Content-Type: application/json' -d '{"outcome":"first"}'
curl -sS -X POST "$API/rounds/close"
curl -sS -X POST "$API/rounds/reopen"
# Correzione della stessa partita, senza cambiare abbinamento o id.
curl -sS -X PUT "$API/matches/1/result" -H 'Content-Type: application/json' -d '{"outcome":"draw"}'
curl -sS -X POST "$API/rounds/close"
curl -sS -X POST "$API/rounds/next"
# Turno 2: riposo a Bruno (id 2), partita 2: Carla contro Ada.
curl -sS -X PUT "$API/matches/2/result" -H 'Content-Type: application/json' -d '{"outcome":"second"}'
curl -sS -X POST "$API/rounds/close"
curl -sS "$API/state"
```

La classifica finale è Ada 4, Carla 3, Bruno 4; viene ordinata per punteggio decrescente e quindi id crescente, dunque Ada, Bruno, Carla. `points` contiene soltanto i punti consolidati, mentre `provisional_points` contiene esclusivamente il contributo del turno aperto, incluso l'eventuale riposo. I riposi consolidati sono esposti come `byes`. Ogni risposta di modifica riuscita include `state`; l'iscrizione include anche `id`. Un errore restituisce un oggetto con campo `error`.
