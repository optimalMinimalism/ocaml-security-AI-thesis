# Broker TCP per MirageOS

Il broker mantiene sottoscrizioni e messaggi conservati esclusivamente in memoria. Ascolta sulla porta TCP 7002 e usa LF come delimitatore. Gli argomenti sono sensibili alle maiuscole; un testo PUB può anche essere vuoto. Le righe terminate con CRLF non sono accettate come equivalenti a LF.

## Dipendenze e compilazione

Servono OCaml 5.x, opam, Dune, MirageOS, Lwt, Cstruct e mirage-stack. Per esempio, con un backend Unix e uno switch opam OCaml 5 già attivo:

```sh
opam install mirage dune lwt cstruct mirage-stack
mirage configure -t unix
make depend
make
```

La configurazione Mirage genera le regole Dune e il Makefile per il target selezionato. Avviare il binario generato con le opzioni di rete appropriate all'ambiente; per esempio, con una rete configurata tramite interfaccia TAP:

```sh
sudo ./dist/status_broker --help
```

Consultare l'output per selezionare l'interfaccia e configurare IPv4 o IPv6. Il binario e i parametri effettivi dipendono dalla versione di Mirage e dal target. Configurare il routing o l'interfaccia TAP in modo che i client possano raggiungere l'indirizzo dell'unikernel.

## Esempio con due client

Sostituire `IP_UNIKERNEL` con l'indirizzo raggiungibile dell'unikernel. In due terminali avviare `nc IP_UNIKERNEL 7002`. Le righe `>` sono inviate dal client e quelle `<` sono ricevute; i prefissi non fanno parte del protocollo.

Client 1 pubblica prima che client 2 si sottoscriva:

```text
> PUB pannello.stato pronto per uso
< OK
```

Client 2 riceve subito il messaggio conservato:

```text
> SUB pannello.stato
< OK
< MESSAGE pannello.stato pronto per uso
> LIST
< TOPICS pannello.stato
```

Una successiva pubblicazione del client 1 produce `OK` sul client 1 e un nuovo `MESSAGE` sul client 2. Se anche il client 1 è sottoscritto, riceve il proprio `MESSAGE` dopo il relativo `OK`.
