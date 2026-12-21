# Risponditore SNTP IPv4

## Compilazione ed esempio Unix

Da un ambiente con opam inizializzato:

```sh
opam switch create . 5.2.1
 eval $(opam env)
opam install . --deps-only -y
dune build unix/server.exe client/client.exe
```

In due terminali, con l'ambiente opam attivo:

```sh
dune exec unix/server.exe -- 8123
```

```sh
dune exec client/client.exe -- 127.0.0.1 8123
```

La porta predefinita è 123; su Unix può richiedere privilegi aggiuntivi. Il server Unix riutilizza lo stesso motore del componente Mirage e stampa le statistiche ogni dieci secondi. Il suo adattatore di orologio usa `Unix.gettimeofday`; nell'unikernel viene usato `Mirage_clock.PCLOCK`.

## Unikernel MirageOS 4

MirageOS 4 non offre il vecchio target `unix`: l'eseguibile sopra costituisce il target di esecuzione Unix di questo progetto. Per costruire invece un vero unikernel, per esempio HVT:

```sh
opam pin add -y sntp-responder .
opam install 'mirage>=4.0.0&<5.0.0'
cd unikernel
mirage configure -t hvt
make depend
make
```

Mirage genera i propri file dune nella directory `unikernel`. L'avvio dell'immagine HVT richiede il consueto dispositivo di rete Solo5 e la configurazione IP dell'ambiente; non è necessario per l'esempio Unix.

`unikernel/config.ml` usa lo stack dual-stack standard di MirageOS 4. L'adattatore in `unikernel.ml` inoltra al servizio esclusivamente datagrammi IPv4. La libreria espone inoltre direttamente il functor richiesto per uno stack `Mirage_stack.V4`:

```ocaml
module Ntp = Sntp_responder.Make (Stack) (Clock)

let start stack =
  let config : Sntp_responder.config = {
    stratum = 2;
    precision = -20;
    reference_id = "LOCL";
  } in
  let service = Ntp.start ~port:123 ~config stack in
  let snapshot = Ntp.stats service in
  ignore snapshot;
  Stack.listen stack
```

`start` registra il listener; il chiamante deve eseguire il ciclo di rete dello stack. Conservando `service`, il codice dell'unikernel può richiamare `stats` in qualsiasi momento. Non registrare un secondo listener sulla stessa porta.

## Semantica

- `requests_received`: tutti i datagrammi IPv4 consegnati al listener, compresi quelli non validi.
- `responses_sent`: scritture UDP terminate con successo; non implica ricezione da parte del client.
- `packets_ignored`: datagrammi con lunghezza, versione o modalità non accettate, oppure non servibili perché l'orologio è fuori dall'intervallo ammesso.

Gli errori d'invio non incrementano né `responses_sent` né `packets_ignored`. I contatori sono `int64`; gli snapshot sono record immutabili. Il componente è pensato per il normale event loop Lwt su un singolo dominio, non per accessi concorrenti da domini OCaml diversi.

Sono ammesse date dal 2020-01-01 incluso al 2036-01-01 escluso. La conversione usa l'era NTP zero e aritmetica intera senza overflow nei prodotti della frazione. Receive e transmit derivano da due letture distinte, che possono comunque produrre valori uguali per la risoluzione dell'orologio. I byte oltre i primi 48 della richiesta vengono ignorati.

Il server presuppone che l'orologio sia sincronizzato: lo stratum e il reference identifier sono configurati, non misurati. Questo esempio non implementa autenticazione né limitazione del traffico; esporlo soltanto sulla rete prevista per il servizio.
