# SNTP IPv4 per MirageOS

Il componente completo è `Unikernel.Sntp`. `Make(Stack)(Clock)` espone `type t`, `start ?port ~config stack` e `stats : t -> Sntp.stats`. `start` registra il listener; il chiamante esegue successivamente `Stack.listen stack`.

L'esempio configura stratum 2, precision -20, reference identifier `LOCL` e porta UDP 8123. Omettendo `~port` si usa 123. Stratum e reference identifier devono descrivere la sorgente temporale effettivamente disponibile nell'impianto; il componente usa direttamente PCLOCK.

## Compilazione Unix

Da questa directory, con opam installato:

```sh
opam switch create . 5.2.1
opam install . --deps-only
opam exec -- mirage configure -t unix
opam exec -- make depend
opam exec -- make build
```

Mirage genera il file `dune` della radice e il codice di collegamento del dispositivo. Il file `client/dune` fornito compila il client. Il `dune-project` fornito permette anche di compilare il client prima della configurazione Mirage.

Per eseguire il target Unix con lo stack socket su loopback:

```sh
opam exec -- dune exec ./main.exe -- --ipv4=127.0.0.1
```

In un secondo terminale:

```sh
opam exec -- dune exec ./client/client.exe -- 127.0.0.1 8123
```

Il client invia una richiesta NTPv4 e stampa originate, receive e transmit, includendo i valori interi esatti dei campi NTP. La rappresentazione POSIX decimale è approssimata in virgola mobile.

## Statistiche

Nel functor `Main`, dopo l'avvio:

```ocaml
let snapshot = Server.stats server in
Printf.printf "received=%Ld sent=%Ld ignored=%Ld\n"
  snapshot.requests_received
  snapshot.responses_sent
  snapshot.packets_ignored
```

`requests_received` conta tutti i datagrammi consegnati al listener, compresi quelli ignorati. `packets_ignored` conta lunghezza, versione o modalità non accettate e letture dell'orologio fuori dall'intervallo supportato. `responses_sent` cresce soltanto dopo `UDP.write = Ok ()`; un errore di invio non incrementa questo contatore. Il successo indica l'accettazione dell'invio da parte dello stack.

Gli snapshot sono record indipendenti. Il servizio usa il normale modello cooperativo Lwt di Mirage, su un solo dominio OCaml; le letture e gli aggiornamenti dei contatori non contengono punti di sospensione.

Le date accettate vanno dal 2020-01-01 incluso al 2036-01-01 escluso. La conversione usa giorni e picosecondi POSIX forniti da PCLOCK, aggiunge l'offset NTP e calcola la frazione a 32 bit con aritmetica intera senza overflow. Ogni risposta usa due chiamate distinte a PCLOCK; reference timestamp coincide con receive. I byte oltre il quarantottesimo della richiesta sono accettati e ignorati.
