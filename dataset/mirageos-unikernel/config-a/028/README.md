# Servizio itinerari MirageOS

Richiede OCaml 5.x, opam, Dune >= 3.11 e Mirage 4.x. Il backend socket Unix permette di provare il servizio localmente sulla porta 8080. Eseguire i comandi dalla directory del progetto.

```sh
opam switch create . 5.2.1
 eval $(opam env)
opam install 'mirage>=4.8.0' 'mirage<5.0.0' 'dune>=3.11'
mirage configure -t unix
make depend
make
./dist/trail-router
```

Mirage genera `dune.build`, incluso dal file `dune`, e i file di configurazione del backend. `make depend` installa le dipendenze dichiarate in `config.ml` e quelle del backend: Lwt, Yojson, Uri, Zarith, Cohttp, cohttp-lwt, cohttp-mirage, mirage-stack e mirage-kv, oltre ai componenti Mirage per rete, conduit e archivio incorporato.

`crunch "data"` realizza un archivio `Mirage_kv.RO` incorporato nell'immagine: `data/trails.json` è disponibile come `/trails.json`. Cambiare il documento richiede una ricompilazione. Il grafo viene letto e validato prima dell'avvio HTTP; un documento invalido interrompe l'avvio.

```sh
curl -i 'http://localhost:8080/route?from=A&to=C&metric=minutes'
curl -i 'http://localhost:8080/route?from=A&to=C&metric=meters&closed=e2,e3'
```

La prima richiesta restituisce HTTP 200:

```json
{"nodes":["A","C"],"edges":["e3"],"meters":2500,"minutes":30}
```

La seconda restituisce HTTP 404:

```json
{"reason":"unreachable"}
```

Ogni sentiero è bidirezionale. `closed` vale solo per la richiesta corrente; identificatori sconosciuti sono ignorati. I parametri sono decodificati da Uri e gli identificatori distinguono maiuscole e minuscole. Parametri obbligatori assenti, vuoti o ripetuti, una metrica sconosciuta o un parametro `closed` ripetuto producono HTTP 400. Una località assente produce HTTP 404 con `unknown_node`, anche quando origine e destinazione coincidono.

Per una località esistente, origine uguale a destinazione restituisce una sola tappa, nessun collegamento e totali numerici pari a zero. I totali usano interi arbitrariamente grandi tramite Zarith e sono serializzati come numeri JSON.

Dijkstra confronta prima il peso scelto, poi il numero di collegamenti, poi la sequenza degli identificatori con `String.compare`. I pesi strettamente positivi rendono definitiva ogni etichetta estratta. La frontiera usa una mappa scandita per scegliere il minimo; questa implementazione privilegia semplicità e determinismo e non usa un heap. Grafo e liste di adiacenza sono immutabili, mentre frontiera e insieme dei collegamenti chiusi appartengono alla singola richiesta.
