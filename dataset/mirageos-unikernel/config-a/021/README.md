# Avventura TCP MirageOS

Implementazione per OCaml 5.x e MirageOS 4.x. Il mondo si configura in `world.ml`; ogni connessione riceve una copia indipendente dello stato degli oggetti e un inventario vuoto. Le strutture immutabili del mondo sono condivise.

## Dipendenze e compilazione Unix

Prerequisiti: opam 2.x, compilatore C, make e pkg-config. Da questa directory:

```sh
opam switch create . ocaml-base-compiler.5.2.1
 eval $(opam env)
opam install 'mirage>=4.0.0&<5.0.0'
mirage configure -t unix
make depend
make
./avventura --port=2323
```

Mirage genera `dune.build`, `Key_gen` e i file di collegamento durante la configurazione e la compilazione. Il file `dune` include le regole generate: eseguire `mirage configure` prima della compilazione. `make depend` installa le dipendenze dichiarate in `config.ml` e quelle dello stack Unix selezionato, incluse Lwt, Cstruct, mirage-flow, mirage-stack e tcpip. La porta predefinita è 2323.

In un altro terminale:

```sh
nc 127.0.0.1 2323
```

## Protocollo

Comandi e risposte usano UTF-8. Ogni comando termina con LF; viene accettato anche CRLF. Ogni risposta termina con LF e può contenere più righe. Le parole di comando e le direzioni vengono confrontate dopo conversione ASCII in maiuscolo. I nomi degli oggetti sono confrontati esattamente, preservando lettere, accenti e maiuscole della configurazione. Sono ignorati gli spazi esterni al comando e al suo argomento.

Una riga può occupare al massimo 65536 byte prima di LF. Superare il limite produce un messaggio e chiude la connessione. Alla chiusura del client viene scartato l'eventuale comando privo di LF. ESCI invia il saluto e chiude la sessione, ignorando eventuali comandi successivi già ricevuti.

## Trascrizione

Le righe precedute da `> ` rappresentano l'input del client; il prefisso non fa parte del protocollo.

```text
Benvenuto!
Sei nell'atrio di una piccola casa.
Uscite: NORD, EST
Oggetti: chiave di ottone
> prendi chiave di ottone
Hai preso: chiave di ottone.
> INVENTARIO
Inventario: chiave di ottone
> VAI nord
Ti sposti verso NORD.
Scaffali di libri circondano una scrivania.
Uscite: SUD
Oggetti: taccuino blu
> PRENDI taccuino blu
Hai preso: taccuino blu.
> PRENDI taccuino blu
Oggetto non presente: taccuino blu.
> VAI EST
Direzione assente: EST.
> SALTA
Comando sconosciuto. Comandi: GUARDA, VAI direzione, PRENDI oggetto, INVENTARIO, ESCI.
> VAI SUD
Ti sposti verso SUD.
Sei nell'atrio di una piccola casa.
Uscite: NORD, EST
Oggetti: nessuno
> VAI EST
Ti sposti verso EST.
Un sentiero attraversa il giardino silenzioso.
Uscite: OVEST
Oggetti: nessuno
> GUARDA
Un sentiero attraversa il giardino silenzioso.
Uscite: OVEST
Oggetti: nessuno
> INVENTARIO
Inventario: chiave di ottone, taccuino blu
> ESCI
Arrivederci!
```

Una seconda connessione parte nuovamente nell'atrio con entrambi gli oggetti nelle stanze originali. Il lettore accumula i byte fino a LF: preserva anche caratteri UTF-8 suddivisi tra letture ed elabora in ordine più comandi ricevuti nella stessa lettura.
