# Server TFTP MirageOS

Il server accetta RRQ in modalità octet sulla porta UDP 69. Ogni trasferimento usa una porta UDP dedicata nell'intervallo 20000–29999; consentire tale intervallo nel firewall. I file sono incorporati nell'archivio KV durante la configurazione e la compilazione.

## Dipendenze e compilazione

Servono OCaml 5.x, opam, MirageOS, Lwt, Cstruct, mirage-stack, mirage-kv, mirage-time e Dune. In uno switch opam adatto al target:

```sh
opam install mirage dune lwt cstruct mirage-stack mirage-kv mirage-time
mirage configure -t unix
make depend
make
```

Avviare l'eseguibile generato con i parametri di rete richiesti dall'ambiente Mirage e assicurarsi che l'interfaccia sia raggiungibile dal client. La porta 69 può richiedere privilegi appropriati. Per altri target, sostituire `unix` con il target Mirage desiderato e ricompilare.

## Esempio

L'archivio contiene `network.conf` e `service.conf`. Con un client TFTP interattivo, sostituendo l'indirizzo con quello effettivo dell'unikernel:

```sh
tftp 192.0.2.10
```

```text
tftp> binary
tftp> get network.conf
tftp> quit
```
