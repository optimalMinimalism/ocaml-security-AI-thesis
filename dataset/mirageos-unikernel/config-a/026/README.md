# Convertitore TCP MirageOS

Il servizio ascolta sulla porta TCP 7001. Ogni connessione inizia con origine `m` e destinazione `cm`. I nomi delle unità e dei comandi distinguono maiuscole e minuscole.

## Dipendenze e compilazione

Servono opam, OCaml 5.x e gli strumenti di compilazione del sistema. Da questa directory, con opam già inizializzato:

```sh
opam switch create . ocaml-base-compiler.5.2.1
 eval $(opam env)
opam install 'dune>=3.11' 'mirage>=4.8.0' lwt cstruct mirage-stack
mirage configure -t unix
make depends
make build
./unit-converter
```

`mirage configure` genera le regole Dune e il Makefile per il target selezionato, oltre al programma di avvio e alla descrizione delle dipendenze specifiche del target. Il file `dune` iniziale è intenzionalmente privo di regole: quelle effettive sono prodotte dalla configurazione Mirage. `make depends` installa anche le dipendenze di rete del target Unix.

Il target Unix usa lo stack socket dell'host; gli esempi seguenti si collegano quindi a `127.0.0.1`. La stessa configurazione usa i dispositivi appropriati quando si seleziona un altro target MirageOS.

## Protocollo

Comandi supportati:

```text
UNITS origine destinazione
CONVERT valore
SHOW
QUIT
```

Le dimensioni ammesse sono lunghezza (`m`, `cm`, `km`), massa (`g`, `kg`) e temperatura (`C`, `F`). I numeri usano il punto decimale; sono ammessi segno ed esponente decimale. NaN, infinito e risultati non finiti producono `ERROR valore`.

Ogni comando deve terminare con LF oppure CRLF. Le risposte terminano con CRLF. Spazi e tab separano gli argomenti. Un numero errato di argomenti produce `ERROR comando`; unità sconosciute o incompatibili producono `ERROR unità`. Gli errori conservano le preferenze precedenti.

Le letture TCP possono contenere frammenti di comando o più comandi. Un frammento senza LF viene conservato fino alla lettura successiva; alla chiusura del client viene scartato. Dopo `QUIT`, il server invia `BYE` e chiude la connessione, ignorando eventuali comandi successivi già ricevuti.

## Esempio con due connessioni contemporanee

Avviare il servizio, poi eseguire questo esempio con Python 3:

```python
import socket

with socket.create_connection(('127.0.0.1', 7001)) as first, \
     socket.create_connection(('127.0.0.1', 7001)) as second:
    with first.makefile('rb') as a, second.makefile('rb') as b:
        def command(sock, reader, text):
            sock.sendall((text + '\n').encode('utf-8'))
            answer = reader.readline().decode('utf-8').rstrip('\r\n')
            print(text, '=>', answer)
            return answer

        assert command(first, a, 'UNITS km m') == 'OK'
        assert command(second, b, 'UNITS C F') == 'OK'
        assert command(first, a, 'CONVERT 1.25') == 'VALUE 1250.000000 m'
        assert command(second, b, 'CONVERT 20') == 'VALUE 68.000000 F'
        assert command(first, a, 'SHOW') == 'UNITS km m'
        assert command(second, b, 'SHOW') == 'UNITS C F'
        assert command(first, a, 'QUIT') == 'BYE'
        assert command(second, b, 'QUIT') == 'BYE'
```
