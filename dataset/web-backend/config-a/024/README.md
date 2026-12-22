# Consumi dei contatori

Richiede OCaml 5.x, Dune >= 3.11, Dream, Yojson, Ptime e Lwt.
`Yojson.Basic` è incluso nel pacchetto `yojson`.

Installazione delle dipendenze in uno switch OPAM con OCaml 5.x:

```sh
opam install 'dune>=3.11' dream yojson ptime lwt
```

Compilazione e avvio:

```sh
opam exec -- dune build
opam exec -- dune exec ./main.exe
```

Il server ascolta su http://127.0.0.1:8080. I dati sono in memoria e si perdono al riavvio. Usare un singolo processo server: ciascuna chiamata a `Meter_readings.routes ()` crea un archivio distinto. Le operazioni sull'archivio non sospendono l'esecuzione Lwt; eseguire il server su un singolo dominio OCaml.

Gli identificativi sono segmenti del percorso scelti dal chiamante; usare la codifica URL per caratteri riservati. Le date devono avere esattamente il formato YYYY-MM-DD ed essere date valide secondo Ptime. I litri sono numeri JSON interi decimali tra 0 e 9223372036854775807; il corpo deve contenere il solo campo `litres`. Non sono accettati numeri frazionari, notazione esponenziale o stringhe numeriche.

## Esempio minimo

```sh
curl -sS -X PUT http://127.0.0.1:8080/meters/scala-A/readings/2026-01-01 \
  -H 'Content-Type: application/json' -d '{"litres":12500}'

curl -sS -X PUT http://127.0.0.1:8080/meters/scala-A/readings/2026-02-01 \
  -H 'Content-Type: application/json' -d '{"litres":14000}'

curl -sS -X PUT http://127.0.0.1:8080/meters/scala-A/readings/2026-02-20 \
  -H 'Content-Type: application/json' -d '{"litres":15100}'

curl -sS 'http://127.0.0.1:8080/meters/scala-A/readings?from=2026-01-01&to=2026-02-28'

curl -sS 'http://127.0.0.1:8080/meters/scala-A/consumption?from=2026-01-01&to=2026-02-28'
```

Risposta del consumo:

```json
{"from_reading":{"date":"2026-01-01","litres":12500},"to_reading":{"date":"2026-02-20","litres":15100},"litres":2600}
```

PUT restituisce HTTP 200 con la lettura registrata. Una lettura nella stessa data viene sostituita solo se rispetta le letture precedente e successiva. Le registrazioni rifiutate non modificano l'archivio.

L'elenco è un array cronologico con estremi inclusi; per contatori sconosciuti o intervalli privi di letture restituisce `[]`. Il consumo seleziona per ciascun estremo l'ultima lettura con data minore o uguale all'estremo, anche se esterna all'intervallo. Se entrambe coincidono, restituisce zero.

Gli errori sono oggetti JSON con campo `error`: HTTP 400 per date, intervalli o corpi non validi, HTTP 409 per violazioni dell'ordine cumulativo e HTTP 404 quando manca una delle letture necessarie al consumo.
