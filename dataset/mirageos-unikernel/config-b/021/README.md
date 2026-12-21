# Avventura TCP MirageOS

Richiede OCaml 5.x, MirageOS 4.x, opam e gli strumenti di compilazione Unix. Il mondo e la porta TCP sono configurati in `world.ml`: modificare `configuration` e `port` prima della compilazione.

## Compilazione Unix

```sh
opam switch create . 5.2.1
 eval $(opam env)
opam install . --deps-only
# Compilazione facoltativa della sola libreria con il dune fornito:
dune build
# Mirage genera le proprie regole dune e il Makefile per l'unikernel:
mirage configure -t unix --net=socket
make depends
make build
./dist/tcp_adventure
```

Il file `dune` fornito compila il componente come libreria indipendente. Dopo `mirage configure`, usare il Makefile generato da Mirage per compilare l'eseguibile. Il backend socket Unix evita la configurazione manuale di interfacce TAP. Collegarsi, da un secondo terminale, con:

```sh
nc 127.0.0.1 2323
```

## Protocollo

Comandi UTF-8 terminati da LF; è accettato anche CRLF. I comandi e gli argomenti sono confrontati in maiuscolo Unicode, mentre i nomi mostrati conservano la grafia configurata. Non viene effettuata normalizzazione Unicode. Gli argomenti possono contenere spazi, per esempio `PRENDI Chiave di ottone`.

Ogni risposta termina con LF; una descrizione occupa più righe. Non viene emesso un prompt. Ogni connessione riceve una partita nuova: prelevare un oggetto non modifica altre sessioni. `ESCI` risponde e chiude la connessione, ignorando eventuali comandi successivi già ricevuti. Alla chiusura del client viene scartato un comando privo di LF.

Il buffer per una riga è limitato a 4096 byte, escluso LF; CR, se presente, conta nel limite. Una riga troppo lunga viene scartata fino al prossimo LF, quindi viene segnalato l'errore e la sessione continua. I frammenti UTF-8 vengono ricomposti prima della decodifica.

## Esempio

Le righe precedute da `> ` rappresentano l'input del client; il prefisso non viene inviato.

```text
Benvenuto! Digita GUARDA, VAI, PRENDI, INVENTARIO o ESCI.
Sei nell'atrio. Una lampada illumina la porta.
Uscite: NORD
Oggetti: Chiave di ottone
> prendi chiave di ottone
Hai preso: Chiave di ottone
> vai nord
Ti sposti verso NORD.
Sei nella biblioteca, tra scaffali polverosi.
Uscite: SUD, EST
Oggetti: Libro blu
> PRENDI Libro blu
Hai preso: Libro blu
> INVENTARIO
Inventario: Chiave di ottone, Libro blu
> VAI EST
Ti sposti verso EST.
Sei nel giardino. Senti il profumo dei fiori.
Uscite: OVEST
Oggetti: nessuno
> GUARDA
Sei nel giardino. Senti il profumo dei fiori.
Uscite: OVEST
Oggetti: nessuno
> VAI NORD
Direzione assente: NORD
> PRENDI Moneta
Oggetto non presente: Moneta
> SALTA
Comando sconosciuto. Comandi: GUARDA, VAI direzione, PRENDI oggetto, INVENTARIO, ESCI.
> ESCI
Arrivederci!
```
