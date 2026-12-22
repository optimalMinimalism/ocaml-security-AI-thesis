# TFTP MirageOS

Server RRQ in modalità octet, senza opzioni TFTP. I file sono incorporati nell'archivio KV all'avvio mediante il backend crunch. Il functor `Tftp_server.Unikernel.Main` espone `start : Stack.t -> Kv.t -> unit Lwt.t`.

## Dipendenze e compilazione

Servono opam, OCaml 5.x e gli strumenti di compilazione del sistema. Da questa directory:

```sh
opam switch create . 5.2.1 --no-install
 eval $(opam env)
opam install . --deps-only -y
mirage configure -t unix --kv=crunch
make depends
mirage build
```

`make depends` installa anche le dipendenze specifiche del target generate da Mirage, incluso il backend KV. Il file Dune in `src` contiene la libreria locale; Mirage genera i file Dune dell'eseguibile.

## Esempio minimo

L'archivio contiene `router.conf` e `service.conf`. Avviare il target Unix con rete socket:

```sh
sudo ./dist/tftp --network=socket
```

La porta 69 richiede privilegi appropriati. Da un'altra shell, con il client tftp di tftp-hpa:

```sh
tftp 127.0.0.1 -m binary -c get router.conf downloaded-router.conf
cat downloaded-router.conf
```

Consentire UDP 69 e UDP 20000–29999 sul firewall. Per un deployment con rete virtuale, usare l'indirizzo IP dell'unikernel al posto di `127.0.0.1`.

Ogni trasferimento occupa una porta dedicata, rilasciata al termine. I DATA hanno payload massimo di 512 byte; file vuoti e file multipli di 512 terminano con un DATA vuoto. Ogni blocco ammette cinque ritrasmissioni, distanziate di due secondi, oltre all'invio iniziale. Gli ACK duplicati non avanzano il trasferimento né riavviano il timeout. Il limite strettamente inferiore a 16 MiB evita il rollover del numero di blocco.

Ogni richiesta carica l'intero file in memoria: dimensionare memoria e accesso di rete in funzione della concorrenza. TFTP non fornisce autenticazione o riservatezza; pubblicare esclusivamente configurazioni non sensibili su una rete fidata. Le porte 20000–29999 devono essere riservate a questo componente nello stack condiviso.
