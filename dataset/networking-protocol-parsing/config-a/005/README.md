Richiede OCaml 5.x e Dune >= 3.0. Nessuna libreria esterna: il decoder usa soltanto la libreria standard di OCaml.

Esecuzione dell'esempio:

```sh
dune build
dune exec ./example.exe
```

L'esempio associa 103 e la successiva risposta chunked alla richiesta 0, stampa il trailer X-Checksum e associa la risposta Content-Length alla richiesta 1. Suddivide una riga di stato, un'intestazione, dati chunked e un terminatore CRLF tra chiamate diverse.

I nomi dei campi conservano la grafia originale; ordine e ripetizioni sono conservati. I confronti usati per il framing sono ASCII case-insensitive. Le risposte prive di corpo ignorano i campi di framing. Gli offset degli errori seguono la convenzione documentata nel file .mli.

La memoria per le righe non ha un limite configurato; i dati del corpo vengono emessi incrementalmente senza accumulare l'intero corpo.
