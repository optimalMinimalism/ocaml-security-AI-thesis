# SRT in OCaml

Dipendenze: OCaml 5.x e Dune >= 3.0. Nessuna libreria esterna.

```sh
opam install 'ocaml>=5.0.0' 'dune>=3.0'
dune build
dune exec ./main.exe
```

L'esempio legge due sottotitoli da una stringa CRLF, applica -1000 ms ed esporta con LF:

```srt
1
00:00:00,000 --> 00:00:01,000
Primo sottotitolo
Su due righe

2
00:00:02,000 --> 00:00:03,500
Secondo sottotitolo

```

Gli indici in ingresso sono sequenze di cifre: non devono essere consecutivi. L'ordine resta quello del documento. Una riga vuota è una riga senza caratteri; gli spazi nel testo sono conservati. Come nel formato SRT, ogni riga non vuota dopo la temporizzazione appartiene al testo fino al separatore successivo.

Gli errori indicano la riga difettosa, oppure la riga attesa in caso di contenuto mancante a fine documento. I tempi sono interi in millisecondi; timestamp oltre `max_int` sono rifiutati. Lo spostamento elimina solo le fini strettamente negative: una fine pari a zero viene mantenuta. Gli overflow positivi dello spostamento sono saturati a `max_int`.
