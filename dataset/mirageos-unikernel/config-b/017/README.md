# TFTP MirageOS unikernel

Server TFTP in sola lettura, modalità octet, senza negoziazione di opzioni. I file presenti in `data/` sono inclusi nell'archivio KV durante la configurazione. Il server usa UDP 69 e una porta UDP dedicata nell'intervallo 20000–29999 per ogni trasferimento. Consentire tali porte nel firewall.

## Dipendenze e compilazione

Usare OCaml 5.x, opam, MirageOS e Dune. Le dipendenze OCaml includono `lwt`, `cstruct`, `ipaddr`, `mirage`, `mirage-stack`, `mirage-kv` e `mirage-time`. Per esempio, con uno switch opam OCaml 5 già attivo:

```sh
opam install mirage dune lwt cstruct ipaddr mirage-stack mirage-kv mirage-time
mirage configure -t unix
make depend
make
```

Il target Unix richiede anche la configurazione di rete e i privilegi necessari per l'interfaccia scelta e per la porta UDP 69. Avviare il binario generato con le opzioni di rete appropriate all'ambiente; consultare `--help` del binario per i parametri disponibili. Per un altro target, sostituire `unix` con il target Mirage appropriato e installarne le dipendenze.

## Esempio client

L'archivio di esempio contiene `network.conf` e `service.conf`. Da un client con `tftp-hpa`, sostituendo l'indirizzo con quello del server:

```sh
tftp 192.0.2.10 -m binary -c get network.conf
```

La dimensione massima accettata è inferiore a 16 MiB. I pacchetti DATA sono ritrasmessi ogni due secondi, fino a cinque ritrasmissioni senza ACK; il trasferimento termina dopo l'ulteriore intervallo di attesa o alla conferma dell'ultimo blocco.
