# Lettore TFTP

Requisiti: OCaml 5.x e Dune >= 3.0. Nessuna libreria OCaml esterna: soltanto la libreria standard. Dune è lo strumento di compilazione.

Eseguire l'esempio:

```sh
dune build
dune exec ./example.exe
```

L'esempio decodifica una RRQ con `blksize=1024` e un DATA con un byte zero nel contenuto.

Il parser riceve esclusivamente il payload UDP. Gli offset degli errori sono a base zero; un campo troncato segnala la lunghezza del datagramma, ossia la posizione del primo byte mancante. Byte successivi al messaggio ERROR o al numero di blocco ACK sono rifiutati. DATA accetta qualsiasi lunghezza, anche zero, dopo il numero di blocco. OACK richiede almeno una coppia di opzioni.

La decodifica è strutturale: non verifica modalità supportate, valori negoziabili o codici di errore registrati. I campi testuali possono essere vuoti se terminati correttamente. Le opzioni duplicate sono conservate, nello stesso ordine dell'input. Soltanto modalità e nomi delle opzioni vengono convertiti in minuscolo ASCII; tutti gli altri byte restano invariati.
