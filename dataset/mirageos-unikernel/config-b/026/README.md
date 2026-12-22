# Convertitore TCP MirageOS

Servizio TCP sulla porta 7001. Ogni connessione parte da `m` verso `cm` e mantiene preferenze indipendenti. Comandi e unità sono sensibili alle maiuscole. Le risposte terminano con LF; l'ingresso accetta LF e CRLF, anche suddivisi fra letture.

## Dipendenze e compilazione

Occorrono opam, OCaml 5.x, Dune >= 3.11 e Mirage 4.x. Le librerie applicative sono `lwt`, `cstruct` e `mirage-stack`; Mirage seleziona e installa le implementazioni dei dispositivi del target.

Esempio su Linux, con backend Unix/socket:

```sh
opam switch create . ocaml-base-compiler.5.2.1
eval $(opam env)
opam install 'dune>=3.11' 'mirage>=4.8&<5.0' lwt cstruct mirage-stack
mirage configure -t unix --net=socket
make depends
make build
./dist/unit-converter
```

`mirage configure` genera i file di build del target, incluso il Dune operativo: il file `dune` iniziale non contiene regole applicative alternative. Non occorre compilarlo prima della configurazione. Il backend socket permette di raggiungere il servizio su `127.0.0.1:7001`.

Per un target unikernel, configurare invece, per esempio, con `mirage configure -t hvt`, quindi eseguire `make depends` e `make build`; avvio, interfacce e indirizzi dipendono dal monitor e dalla rete configurati.

## Due connessioni indipendenti

Avviare due terminali con `nc 127.0.0.1 7001`, mantenendoli entrambi aperti. Le righe precedute da `>` sono da digitare; le altre sono risposte del server.

Connessione A:

```text
> UNITS km m
OK
> CONVERT 1.25
VALUE 1250.000000 m
```

Connessione B, mentre A è ancora aperta:

```text
> SHOW
UNITS m cm
> UNITS C F
OK
> CONVERT 20
VALUE 68.000000 F
> UNITS kg m
ERROR unità
> SHOW
UNITS C F
> QUIT
BYE
```

Di nuovo nella connessione A:

```text
> SHOW
UNITS km m
> CONVERT 0.5
VALUE 500.000000 m
> QUIT
BYE
```

## Protocollo

- `UNITS origine destinazione`: `OK`, oppure `ERROR unità`.
- `CONVERT valore`: `VALUE numero unità`, con sei decimali, oppure `ERROR valore`.
- `SHOW`: `UNITS origine destinazione`.
- `QUIT`: `BYE`, poi chiusura della connessione.
- Comandi sconosciuti, vuoti o con arità errata: `ERROR comando`.

Le unità ammesse sono `m`, `cm`, `km`, `g`, `kg`, `C`, `F`. Sono consentiti spazi e tab fra gli argomenti. I numeri usano il punto decimale, con segno ed esponente decimale opzionali; NaN e infinito non sono accettati. I calcoli usano i float OCaml a doppia precisione.

Gli errori di protocollo non modificano le preferenze. Un frammento senza LF viene conservato fino alla lettura successiva; se il peer chiude prima del terminatore, viene scartato. Dopo `QUIT` non vengono eseguiti altri comandi eventualmente già ricevuti. Gli errori di trasporto chiudono soltanto la connessione interessata.
