# Coap_datagram

Richiede OCaml 5.x e Dune 3.0 o successivo. Il codice usa esclusivamente la libreria standard OCaml; non sono necessarie librerie esterne.

Eseguire l'esempio dalla directory del progetto:

```sh
dune exec ./example.exe
```

L'esempio decodifica le opzioni Uri-Path `sensors` e `temp` e il payload `hello`. Token, valori delle opzioni e payload sono stringhe binarie. Gli offset degli errori sono indici di byte a partire da zero; quando mancano byte, l'offset indica la fine del datagramma.
