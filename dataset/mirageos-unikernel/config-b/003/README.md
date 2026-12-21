# Registro di misure MirageOS

Lettore OCaml 5.x senza operazioni di scrittura sul dispositivo. L'immagine deve rimanere immutabile durante l'esecuzione: il servizio non implementa snapshot di modifiche esterne.

## Dipendenze e compilazione Unix

Sono necessari opam, un compilatore C, pkg-config e GMP (per Zarith). Con MirageOS 4.x:

```sh
opam switch create . 5.2.1
eval $(opam env)
opam install mirage dune ocamlfind lwt mirage-block cstruct io-page zarith cohttp-mirage cohttp-lwt uri yojson

# Preparare l'immagine prima di configurare/avviare l'unikernel.
dune exec ./tools/make_image.exe -- measurements.img

mirage configure -t unix --net=socket
make depend
make
./dist/measurements
```

Il server ascolta sulla porta TCP 8080. Eseguire il binario dalla directory contenente `measurements.img`. Il dispositivo è configurato mediante `block_of_file`; il codice applicativo usa soltanto `get_info` e `read`, mai `write`, `disconnect` o operazioni di formattazione.

Mirage genera il `dune` principale, `main.ml`, gli eventuali file Dune di supporto, il manifesto opam e il Makefile: non sono sorgenti da scrivere manualmente. `make depend` installa anche le dipendenze specifiche del backend selezionato. Il file Dune mantenuto manualmente è `tools/dune`. Mirage può aggiornare i metadati Dune durante la configurazione.

## Due richieste di paginazione

Da un secondo terminale:

```sh
curl -s 'http://127.0.0.1:8080/records?offset=0&limit=2'
curl -s 'http://127.0.0.1:8080/records?offset=2&limit=2'
```

Risposte:

```json
{"total":3,"records":[{"timestamp_ms":"1700000000000","code":10,"value":1.5},{"timestamp_ms":"1700000001000","code":-7,"value":-2.25}],"next_offset":2}
{"total":3,"records":[{"timestamp_ms":"1700000002000","code":42,"value":3.0}],"next_offset":null}
```

`GET /records` equivale a offset 0 e limit 20. Un offset maggiore o uguale al totale restituisce records vuoto e next_offset null. Offset deve rientrare in un int OCaml non negativo; limit deve essere fra 1 e 100. Sono ammessi soltanto numeri decimali senza segno. Parametri sconosciuti, duplicati o privi di valore restituiscono 400; errori di lettura restituiscono 500. Altri percorsi restituiscono 404, altri metodi su `/records` restituiscono 405.

## Lettura e validazione

All'avvio vengono letti soltanto i settori necessari agli otto byte dell'intestazione. Il conteggio unsigned viene confrontato con `max_int`; la dimensione richiesta viene confrontata con la capacità mediante aritmetica Zarith, senza overflow intermedio. Intestazioni illeggibili, capacità insufficienti e metadati del dispositivo invalidi impediscono l'avvio con una diagnostica.

Ogni pagina legge solo il proprio intervallo arrotondato ai settori interi. Il buffer contiguo comprende anche eventuali record a cavallo dei settori; ogni campo è decodificato esplicitamente little-endian. Timestamp e codice sono interpretati rispettivamente come int64 e int32 con segno. Eventuale padding finale è ignorato. Non vengono caricati tutti i record all'avvio.
