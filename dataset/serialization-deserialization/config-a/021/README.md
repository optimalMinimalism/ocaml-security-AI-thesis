# Srt

Dipendenze: OCaml 5.x e Dune >= 3.0. Il codice usa soltanto la libreria standard OCaml.

Compilazione ed esecuzione dell'esempio:

```sh
dune build
dune exec ./main.exe
```

L'esempio legge due sottotitoli da una stringa CRLF, applica uno spostamento di -1000 ms e stampa:

```srt
1
00:00:00,000 --> 00:00:01,000
Prima riga
Seconda riga

2
00:00:02,000 --> 00:00:03,500
Altro sottotitolo

```

Gli errori restituiti da `decode` contengono un numero di riga a partire da 1. Se manca una riga alla fine del documento, il numero indica la posizione della riga attesa. La riga temporale usa esattamente uno spazio su ciascun lato di `-->`.

L'ordine originale viene conservato, anche quando i tempi non sono crescenti. Una fine spostata esattamente a zero conserva il sottotitolo; una fine negativa lo elimina. Per evitare overflow, `shift` satura a `max_int` i tempi che superano il limite rappresentabile.
