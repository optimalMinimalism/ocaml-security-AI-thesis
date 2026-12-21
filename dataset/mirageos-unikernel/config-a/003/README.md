# Registro di misure MirageOS

Implementazione per OCaml 5.x e MirageOS 4.x con backend Unix/Solo5 SPT. Il target Mirage `spt` esegue un processo Unix su Linux; richiede il tender `solo5-spt`. Non usa il vecchio target `unix` delle precedenti versioni Mirage.

Il server usa direttamente `Cohttp_mirage.Server.Make(Stack.TCP)`: la configurazione collega il dispositivo a blocchi e lo stack TCP/IP richiesti dal backend HTTP. Ascolta sulla porta TCP 8080. Non esegue scritture sul dispositivo.

Dipendenze dirette: mirage, dune >= 3.11, ocaml >= 5.0, lwt, mirage-block, cstruct, cohttp-mirage, uri, yojson, zarith, io-page, tcpip e logs. Mirage seleziona e installa le dipendenze del backend tramite `make depend`.

## Compilazione

Da questa directory, in un ambiente Linux con opam:

```sh
opam switch create . 5.2.1
opam install dune mirage cstruct
opam exec -- dune exec ./example/make_image.exe -- measurements.img
opam exec -- mirage configure -t spt
opam exec -- make depend
opam exec -- make
```

Mirage genera il codice di collegamento `main.ml`, gli stanza di compilazione in `dune.build`, i file Dune del contesto Mirage, il Makefile e i metadati opam. Questi file dipendono dalla versione installata di Mirage e vengono prodotti da `mirage configure`; non vanno scritti manualmente. Il file Dune alla radice è intenzionalmente vuoto, mentre `example/dune` compila il generatore indipendente.

Per eseguire il target Unix SPT, installare il tender Solo5 SPT e predisporre un'interfaccia TAP. Esempio su Linux, sostituendo `UTENTE` con il proprio utente:

```sh
sudo ip tuntap add dev tap0 mode tap user UTENTE
sudo ip addr add 10.0.0.1/24 dev tap0
sudo ip link set tap0 up
solo5-spt --net:service=tap0 --block:storage=measurements.img \
  dist/measurement-viewer.spt --ipv4=10.0.0.2/24 --ipv4-gateway=10.0.0.1
```

`service` e `storage` sono i nomi delle risorse Solo5 normalmente assegnati da Mirage rispettivamente alla rete predefinita e al primo dispositivo a blocchi. Verificare i nomi nel manifest prodotto dalla propria versione di Mirage e usare quelli nelle opzioni del tender.

## Due richieste

```sh
curl 'http://10.0.0.2:8080/records?offset=0&limit=2'
curl 'http://10.0.0.2:8080/records?offset=2&limit=2'
```

Risposte:

```json
{"total":3,"records":[{"timestamp_ms":"1700000000000","code":10,"value":21.5},{"timestamp_ms":"1700000001000","code":-2,"value":22.25}],"next_offset":2}
```

```json
{"total":3,"records":[{"timestamp_ms":"1700000002000","code":30,"value":-0.5}],"next_offset":null}
```

In assenza dei parametri si usano offset 0 e limit 20. Parametri vuoti, ripetuti, con segno, non decimali o non rappresentabili da un int producono 400; limit deve essere tra 1 e 100. Un offset almeno pari al totale restituisce records vuoto e next_offset null. Parametri aggiuntivi vengono ignorati.

All'avvio viene letta soltanto l'intestazione, attraverso i settori che la contengono. Il conteggio unsigned viene confrontato con max_int e la dimensione dichiarata con la capacità, usando aritmetica esatta anche oltre il limite signed int64 dei byte. Ogni pagina legge un'unica sequenza dei soli settori necessari, inclusi quelli condivisi da record che attraversano un confine. I buffer sono allocati con io-page. Un errore iniziale interrompe l'avvio con una diagnostica; gli errori successivi restituiscono 500.

Il dispositivo deve restare immutabile durante l'esecuzione: il lettore conserva il totale verificato all'avvio e non implementa snapshot di modifiche esterne. Il padding finale dell'immagine è ammesso. Il programma di esempio produce un settore da 512 byte, con tre record e padding a zero.
