# TFTP MirageOS in sola lettura

Il server accetta RRQ octet senza opzioni, con nomi relativi all'archivio `data`. Ogni trasferimento usa una porta UDP tra 20000 e 29999, rilasciata al termine. I blocchi contengono al massimo 512 byte; un file vuoto o di dimensione multipla di 512 termina con un DATA vuoto. Gli ACK duplicati non fanno avanzare il trasferimento.

Il timeout è di due secondi. Dopo l'invio iniziale sono consentite cinque ritrasmissioni; il trasferimento termina se anche l'ultima rimane senza ACK per due secondi. Un errore di invio o un ERROR del client termina il trasferimento. I file vengono caricati in memoria per tutta la durata del trasferimento.

## Dipendenze e compilazione

Servono OCaml 5.x, opam, Dune e Mirage 4.x. Le librerie applicative sono `lwt`, `cstruct`, `ipaddr`, `mirage-stack`, `mirage-kv` e `mirage-time`. Mirage seleziona le implementazioni di rete, tempo e archivio per il target.

Da questa directory, con uno switch OCaml 5.x attivo:

```sh
opam install 'mirage>=4.0.0' 'dune>=3.11'
mirage configure -t unix
make depend
make
```

`make depend` installa le dipendenze dichiarate dalla configurazione. Il backend KV scelto da `kv_ro` rende disponibili i due file della directory `data`.

## Esempio minimo

Per una prova locale con il backend di rete socket Unix:

```sh
mirage configure -t unix --net=socket
make depend
make
sudo ./dist/tftp-ro
```

La porta iniziale è UDP 69; su Unix può richiedere privilegi di bind. Consentire anche UDP 20000–29999 nel firewall. In un altro terminale, con il client `tftp` di tftp-hpa:

```sh
tftp 127.0.0.1 -m octet -c get router.conf router.download.conf
cat router.download.conf
```

Il risultato contiene `hostname=router-demo` e `address=192.168.1.1`. Il secondo file disponibile è `service.conf`. Il protocollo non fornisce autenticazione: distribuire soltanto configurazioni adatte alla rete in cui si avvia il server.
