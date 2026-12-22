# Lettore di datagrammi TFTP

Requisiti: OCaml 5.x e Dune 3.0 o successivo. Il modulo usa soltanto la libreria standard; non servono librerie OCaml esterne. Dune è lo strumento di compilazione.

Dalla directory del progetto:

```sh
dune build
dune exec ./example.exe
```

L'esempio interpreta una RRQ con modalità `OcTeT` e opzione `BLKSIZE`, quindi un DATA del blocco 1 contenente anche byte zero e 255.

Output:

```text
RRQ: file="example.bin" mode="octet"
  blksize="1024"
DATA: blocco=1 byte=5 contenuto="ABC\000\255"
```

L'API è `Tftp_packet.parse : string -> (packet, error) result`. Le stringhe rappresentano byte, senza decodifica Unicode. I numeri di blocco e i codici di errore sono interi senza segno a 16 bit letti in big-endian.

Gli errori riportano un offset a partire da zero e una descrizione. I campi troncati indicano il primo byte mancante; opcode sconosciuti indicano il byte zero; byte successivi a un ACK o al terminatore di un ERROR indicano il primo byte aggiuntivo.
