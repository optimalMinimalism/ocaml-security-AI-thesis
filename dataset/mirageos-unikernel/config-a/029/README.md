# Broker MirageOS

Broker TCP in memoria sulla porta 7002, con OCaml 5.x, Lwt, Cstruct e Mirage_stack.V4V6.

## Configurazione e compilazione

Servono opam, un compilatore C, make e le dipendenze di sistema richieste dal backend Mirage. Da questa directory:

```sh
opam switch create . ocaml-base-compiler.5.2.1
 eval $(opam env)
opam install dune mirage lwt cstruct mirage-stack
mirage configure -t unix
make depend
make build
./dist/broker
```

Mirage genera `dune.build`, il Makefile e i metadati delle dipendenze durante la configurazione. Il file Dune incluso li utilizza; non occorre scriverli manualmente. `make depend` installa anche le dipendenze del backend selezionato, incluso lo stack TCP/IP. Per altri backend usare il relativo target di `mirage configure`.

## Protocollo

Ogni comando termina con LF. I verbi sono sensibili alle maiuscole. Gli argomenti non vuoti ammettono esclusivamente lettere ASCII, cifre, trattino e punto. Non viene rimosso CR: usare LF anche nei client.

- `SUB argomento`: risponde `OK`, poi consegna l'eventuale messaggio conservato. Una sottoscrizione ripetuta risponde solamente `OK`.
- `UNSUB argomento`: risponde `OK`, anche se la sottoscrizione non esiste.
- `PUB argomento testo`: risponde `OK`, conserva il testo e accoda gli eventi `MESSAGE argomento testo` a tutti gli iscritti, incluso il mittente quando iscritto.
- `LIST`: risponde `TOPICS` seguito dagli argomenti con messaggio conservato, ordinati lessicograficamente.
- Una riga non valida riceve letteralmente `ERROR comando`.

Il testo di PUB conserva tutti i caratteri dopo lo spazio che separa argomento e testo, inclusi ulteriori spazi. È ammesso un testo vuoto: `PUB stato ` pubblica una stringa vuota. Una riga incompleta alla chiusura della connessione viene scartata.

## Esempio con due client

Aprire due terminali con `nc 127.0.0.1 7002`. Le righe precedute da `>` sotto sono input da digitare, senza il prefisso; le altre sono risposte del broker.

Client A:

```text
> PUB pannello.stato pronto ora
OK
```

Client B, dopo la pubblicazione di A:

```text
> SUB pannello.stato
OK
MESSAGE pannello.stato pronto ora
> SUB pannello.stato
OK
> LIST
TOPICS pannello.stato
```

Client A:

```text
> SUB pannello.stato
OK
MESSAGE pannello.stato pronto ora
> PUB pannello.stato aggiornato
OK
MESSAGE pannello.stato aggiornato
```

Anche il client B riceve:

```text
MESSAGE pannello.stato aggiornato
```

## Concorrenza e memoria

Un mutex condiviso serializza i comandi e l'accodamento delle risposte senza attendere operazioni TCP nella sezione critica. Ogni connessione ha una coda FIFO e un solo writer: l'ordine delle pubblicazioni è preservato e le scritture delle diverse risposte non si sovrappongono. `OK` viene accodato prima degli eventi prodotti dal medesimo comando. La chiusura o un errore di scrittura elimina tutte le sottoscrizioni della connessione.

I messaggi conservati restano disponibili fino al termine dell'istanza. Questa implementazione non impone limiti alla lunghezza delle righe, al numero di argomenti o alle code dei destinatari lenti: dimensionare la memoria e usare client fidati.
