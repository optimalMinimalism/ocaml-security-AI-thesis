# Registro di misure

Il lettore apre il dispositivo una sola volta e controlla che l'intestazione e la dimensione dichiarata siano valide. Ogni richiesta legge soltanto i settori che contengono la pagina. L'immagine non viene modificata dal servizio. Timestamp e codici sono interpretati rispettivamente come interi signed a 64 e 32 bit. L'immagine deve contenere soltanto valori floating point finiti.

## Dipendenze e build Unix

Usare OCaml 5.x e installare MirageOS, dune, mirage-block, cstruct, cohttp-mirage, uri e yojson tramite opam. Servono inoltre i pacchetti transitivi del backend Unix di MirageOS.

```sh
opam install mirage dune mirage-block cstruct cohttp-mirage uri yojson
# Genera l'immagine prima della configurazione.
dune exec ./tools/make_image.exe -- measurements.img
mirage configure -t unix
make depend
make
```

`mirage configure` genera i file di build del unikernel, inclusi `dune` e `main.ml`; non modificarli manualmente. Il file `tools/dune` serve esclusivamente al generatore dell'immagine. Avviare il binario Unix generato da Mirage con le opzioni di rete appropriate all'ambiente, per esempio una rete configurata tramite tap. Il servizio ascolta sulla porta TCP 8080.

## Esempio di paginazione

Sostituire `HOST` con l'indirizzo raggiungibile del unikernel:

```sh
curl 'http://HOST:8080/records?offset=0&limit=2'
curl 'http://HOST:8080/records?offset=2&limit=2'
```

La prima risposta contiene i primi due record e `next_offset: 2`; la seconda contiene il terzo e `next_offset: null`. Un'immagine non valida interrompe l'avvio con una diagnostica. Parametri duplicati, non decimali o fuori intervallo producono HTTP 400; errori di lettura durante una richiesta producono HTTP 500.
