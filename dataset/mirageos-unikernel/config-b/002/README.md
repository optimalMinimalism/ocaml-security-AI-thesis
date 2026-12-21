# Aggregatore UDP MirageOS

## Dipendenze e build Unix

Questa configurazione usa l'API `Key` di Mirage 4.4.2 e OCaml 5.x. Non sostituire automaticamente Mirage con una versione che usa una diversa API di configurazione.

Con opam installato, nella directory del progetto:

```sh
opam switch create . ocaml-base-compiler.5.1.1
 eval $(opam env)
opam install dune mirage.4.4.2
mirage configure -t unix --net=socket
make depend
make
```

Le dipendenze applicative sono dichiarate in `config.ml`: Lwt, mirage-stack, mirage-time, mirage-clock, cstruct, ipaddr, yojson e zarith. Mirage aggiunge le implementazioni Unix dei dispositivi. Zarith richiede anche GMP, normalmente installato dalle dipendenze di sistema opam.

`config.ml`, `unikernel.ml`, `dune`, `dune-project` sono sorgenti del progetto. `dune.build`, `dune.config`, `dune-workspace`, `Makefile`, `Key_gen` e il codice di collegamento sotto `mirage/`, quando presenti, sono generati da Mirage: non vanno scritti o modificati manualmente. Il file `dune` include il file di build generato. Mirage può aggiornare i metadati Dune durante la configurazione.

Avvio:

```sh
./dist/udp-aggregator --listen-port=9000 --window-ms=1000 \
  --collector-ip=127.0.0.1 --collector-port=9001
```

I parametri vengono validati prima di aprire il listener. La durata deve essere un intero positivo rappresentabile in nanosecondi signed a 64 bit. Le porte devono essere comprese tra 1 e 65535.

## Protocollo e temporizzazione

Un payload contiene esattamente `nome=valore`, senza spazi o newline. Il nome accetta esclusivamente `[A-Za-z0-9_-]+`. Il valore segue la grammatica:

```text
[+-]?([0-9]+(\.[0-9]*)?|\.[0-9]+)([eE][+-]?[0-9]+)?
```

Viene convertito in binary64: NaN, infinito e overflow sono rifiutati; l'underflow segue la conversione OCaml. Non sono accettati numeri esadecimali, underscore o byte aggiuntivi.

L'origine temporale è acquisita all'avvio del componente. La finestra `k` è `[origine + k*durata, origine + (k+1)*durata)`. L'istante di ricezione è quello osservato all'ingresso del callback UDP: lo stack non espone il timestamp di arrivo fisico del pacchetto. Il componente presuppone il normale modello cooperativo Mirage/Lwt su un singolo dominio.

Sia il timer sia il callback fanno avanzare le finestre prima di qualsiasi sospensione. Un timer in ritardo non assegna misure alla finestra sbagliata. Si salta direttamente all'indice corrente, senza creare riepiloghi per le finestre vuote. L'invio avviene separatamente, in ordine di finestra e poi di nome: ritardi del collettore non alterano l'assegnazione temporale. L'esecuzione deve restare entro l'intervallo signed a 64 bit del clock monotono.

Conteggio e somma usano interi arbitrari: la somma è esatta rispetto ai valori binary64 ricevuti, evitando overflow intermedi. La media è arrotondata nearest-even a binary64; minimo e massimo mantengono i valori ricevuti.

UDP non garantisce consegna, ordine o assenza di duplicati. Gli errori di invio vengono registrati senza ritentare. I riepiloghi che superano il limite IPv4 UDP di 65507 byte vengono registrati e scartati. La coda di invio e il numero di metriche non sono limitati: in produzione occorrono dimensionamento e controllo degli accessi adeguati al traffico atteso.

## Esempio minimo

Avviare prima il collettore in un terminale:

```sh
python3 example.py collect
```

Avviare poi l'unikernel e, subito dopo, in un altro terminale:

```sh
python3 example.py send
```

La tempistica del trasmettitore è relativa al suo avvio, non sincronizzata con l'unikernel. Per ottenere gli indici riportati sotto, avviarlo entro i primi 600 ms dell'unikernel, senza ritardi di scheduling rilevanti.

Per misure ricevute agli istanti relativi seguenti:

| Secondi | Payload |
|---|---|
| 0.10 | temperatura=20 |
| 0.20 | temperatura=24 |
| 0.30 | pressione=1000 |
| 0.40 | pressione=1004 |
| 2.20 | temperatura=30 |
| 2.30 | pressione=990 |

si ottengono, a fine finestra 0:

```json
{"window":0,"name":"pressione","count":2,"mean":1002.0,"min":1000.0,"max":1004.0}
{"window":0,"name":"temperatura","count":2,"mean":22.0,"min":20.0,"max":24.0}
```

La finestra 1 è vuota: nessun datagramma. A fine finestra 2:

```json
{"window":2,"name":"pressione","count":1,"mean":990.0,"min":990.0,"max":990.0}
{"window":2,"name":"temperatura","count":1,"mean":30.0,"min":30.0,"max":30.0}
```

Ogni riga rappresenta un datagramma distinto; la grafia equivalente dei numeri JSON può variare con la versione di Yojson.
