# Servizio di conversione

Richiede OCaml 5.x, MirageOS, mirage-stack, Lwt e Cstruct. In uno switch opam con OCaml 5, installare gli strumenti e configurare il target Unix:

```sh
opam install mirage mirage-stack lwt cstruct
mirage configure -t unix
make depend
make
```

Avviare il binario generato con le opzioni di rete appropriate all'ambiente MirageOS Unix. Il servizio ascolta sulla porta TCP 7001 dell'indirizzo configurato. Per un target diverso, sostituire `unix` nel comando di configurazione con il target supportato desiderato.

Esempio con due connessioni TCP distinte, mostrate separatamente; `HOST` è l'indirizzo del servizio:

```text
$ nc HOST 7001
UNITS km m
OK
CONVERT 1.5
VALUE 1500.000000 m
SHOW
UNITS km m
QUIT
BYE
```

```text
$ nc HOST 7001
UNITS C F
OK
CONVERT 20
VALUE 68.000000 F
SHOW
UNITS C F
QUIT
BYE
```

Ogni nuova connessione inizia con `m` e `cm`. I numeri accettano un segno facoltativo e un punto decimale; i comandi terminano con LF o CRLF.
