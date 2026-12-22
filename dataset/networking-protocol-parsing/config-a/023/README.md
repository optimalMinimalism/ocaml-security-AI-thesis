Richiede OCaml 5.x e Dune >= 3.0. Non sono necessarie librerie OCaml esterne: il modulo usa soltanto la libreria standard.

Esecuzione:

```sh
dune exec ./example.exe
```

Output atteso:

```text
Trasmissione Unix: 1700000000.500000
```

`Ntp_packet.parse ~reference_unix datagram` restituisce un record oppure un errore. Le componenti grezze dei timestamp sono int64 non negativi; `unix` contiene l'istante convertito oppure `None` per gli otto byte nulli. Reference identifier e byte successivi all'intestazione sono stringhe binarie conservate senza interpretazione.
