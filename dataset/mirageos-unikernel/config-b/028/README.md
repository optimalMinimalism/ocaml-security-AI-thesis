# Trail router MirageOS

Unikernel OCaml 5.x con HTTP sulla porta TCP 8080. `config.ml` collega esplicitamente lo stack `Mirage_stack.V4V6`, un archivio `Mirage_kv.RO` e il server Cohttp-Mirage. Il dispositivo `crunch` incorpora `data/trails.json` nell'archivio come `/trails.json`; il documento viene letto e validato una sola volta, prima dell'avvio HTTP.

## Dipendenze e compilazione

Servono opam, strumenti di compilazione C, pkg-config e le librerie di sviluppo GMP per Zarith. Usare Mirage 4.x con un compilatore OCaml 5.x, per esempio:

```sh
opam switch create . ocaml-base-compiler.5.2.1
 eval $(opam env)
opam install 'dune>=3.11' 'mirage>=4.8.0&<5.0.0'
mirage configure -t unix
make depend
make build
```

Le dipendenze applicative sono dichiarate in `config.ml`: Lwt, Yojson, Uri, Zarith, Cohttp, cohttp-lwt, cohttp-mirage, mirage-stack e mirage-kv. Mirage aggiunge le dipendenze dei dispositivi, inclusi conduit e crunch. `mirage configure` genera `dune.build`, incluso dal file `dune`: non occorre crearlo manualmente.

Avvio sul target Unix, con rete socket:

```sh
./dist/trail_router --net=socket
```

## Richieste minime

```sh
curl -i 'http://127.0.0.1:8080/route?from=A&to=C&metric=minutes'
curl -i 'http://127.0.0.1:8080/route?from=A&to=C&metric=meters&closed=e2'
```

La prima risposta contiene:

```json
{"nodes":["A","C"],"edges":["e3"],"meters":2500,"minutes":30}
```

Anche la seconda sceglie `e3`: il percorso più corto attraverso B è escluso dalla chiusura di `e2`. I collegamenti sono percorribili in entrambe le direzioni e gli identificatori di chiusura sconosciuti vengono ignorati.

## Semantica

- Parametri `from`, `to`, `metric` obbligatori e non vuoti; metriche ammesse: `meters`, `minutes`. Errori: HTTP 400.
- Parametri riconosciuti ripetuti: HTTP 400. Parametri aggiuntivi ignorati.
- `closed` è facoltativo; valori vuoti non chiudono collegamenti.
- Località assente: HTTP 404, `{"reason":"unknown_node"}`.
- Destinazione irraggiungibile: HTTP 404, `{"reason":"unreachable"}`.
- Origine uguale alla destinazione, se presente nel grafo: una sola località, nessun collegamento, entrambi i totali numerici uguali a zero.
- Endpoint diverso: HTTP 404. Metodo diverso da GET su `/route`: HTTP 405.

Dijkstra ordina le etichette per peso della metrica, numero di collegamenti, quindi sequenza lessicografica degli ID dei collegamenti, confrontati tramite `String.compare`. I pesi strettamente positivi consentono di terminare quando viene estratta la destinazione. Gli interi arbitrari Zarith evitano overflow nei pesi e nei totali; il JSON restituisce numeri, non stringhe. Il grafo è immutabile e tutte le strutture della ricerca sono locali alla richiesta. JSON malformato, ID duplicati, estremi assenti e pesi non interi o non positivi impediscono l'avvio.
