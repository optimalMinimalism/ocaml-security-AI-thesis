# Vista del registro

L'immagine contiene un'intestazione unsigned little-endian di otto byte, seguita da record di 20 byte. Il codice viene interpretato come int32 con segno. Il dispositivo deve contenere soltanto valori floating-point finiti, come previsto dal formato di ingresso. Il servizio non scrive sul dispositivo.

Con OCaml 5 e opam, installare Mirage e le dipendenze:

```sh
opam install mirage mirage-block cstruct lwt cohttp-mirage uri yojson dune
```

Creare l'immagine di esempio e configurare il target Unix:

```sh
dune exec ./example/make_image.exe
mirage configure -t unix
make depend
make
```

`mirage configure` genera i file di build e il codice di collegamento specifici del target, inclusi `dune` e `main.ml`; non modificarli manualmente. Il nome esatto dell'eseguibile è indicato dall'output della build. Avviarlo con i parametri di rete del backend Unix, consultabili con `--help`; il server HTTP usa la configurazione predefinita di Mirage.

Con il server raggiungibile sulla porta HTTP configurata, per esempio:

```sh
curl 'http://127.0.0.1/records?offset=0&limit=2'
curl 'http://127.0.0.1/records?offset=2&limit=2'
```

La prima risposta contiene i primi due record e `next_offset: 2`; la seconda contiene il terzo e `next_offset: null`. L'accesso di rete del target Unix può richiedere la configurazione di un'interfaccia TAP e dei relativi privilegi, secondo il backend Mirage installato.
