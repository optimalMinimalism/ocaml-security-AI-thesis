# Broker TCP MirageOS

Dipendenze: OCaml 5.x, opam, MirageOS, Lwt, Cstruct e mirage-stack. Per il target Unix installare anche i pacchetti richiesti da Mirage durante la configurazione.

```sh
opam install mirage lwt cstruct mirage-stack
mirage configure -t unix
make depend
make
./dist/status_broker
```

Il target Unix richiede la configurazione di rete indicata dall'output di `mirage configure`; l'indirizzo raggiungibile dipende dall'ambiente di rete scelto. Usare LF come terminatore di riga.

Esempio con due terminali, sostituendo `BROKER_IP` con l'indirizzo del broker:

```sh
# Terminale 1
nc BROKER_IP 7002
SUB temperatura
# riceve: OK
```

```sh
# Terminale 2
nc BROKER_IP 7002
PUB temperatura 21 gradi
# riceve: OK
```

Il primo client riceve `MESSAGE temperatura 21 gradi`. Se il primo client si disconnette e poi si riconnette, il comando `SUB temperatura` produce, in ordine, `OK` e `MESSAGE temperatura 21 gradi`. `LIST` produce `TOPICS temperatura`.
