# Decoder HTTP/1.1 incrementale

Richiede OCaml 5.x e Dune >= 3.0. Nessuna libreria OCaml esterna: soltanto la libreria standard.

```sh
dune build
dune exec ./example.exe
```

L'esempio associa `103` e la successiva risposta chunked alla richiesta 0; la risposta con Content-Length appartiene alla richiesta 1. Divide righe, dati e un terminatore CRLF tra chiamate diverse.

## Contratto

- `create` richiede almeno un metodo; una lista vuota solleva `Invalid_argument`.
- Nomi e valori dei campi vengono conservati, con rimozione dei soli SP/HTAB esterni ai valori. Ordine e ripetizioni sono preservati. I confronti interni dei nomi sono ASCII case-insensitive.
- `Headers` viene emesso al completamento della sezione intestazioni, anche quando il successivo controllo del framing genera `Error`. Il codice 101 viene invece rifiutato già sulla riga di stato.
- I corpi sono stringhe binarie; `Body` non contiene mai una stringa vuota. Nessuna decompressione o decodifica del contenuto viene effettuata.
- I trailer sono sempre emessi per chunked, anche se vuoti, e non modificano il framing.
- Gli offset sono `int64`, assoluti e a base zero. Gli errori CRLF indicano il byte inatteso; gli errori sintattici delle righe indicano l'inizio della riga; gli errori di framing indicano l'inizio della riga vuota conclusiva delle intestazioni. Gli errori EOF indicano la lunghezza totale ricevuta. I byte in eccesso indicano il primo byte successivo all'ultima risposta.
- Una risposta delimitata dalla chiusura consuma tutti i byte successivi fino a `finish`. Se rimangono altre richieste, `finish` emette prima il completamento di quella risposta, poi l'errore per le richieste senza risposta.
- Dopo `Error` o `finish`, ogni chiamata restituisce la lista vuota. Gli eventi precedenti a un errore rimangono disponibili.

La memoria persistente contiene soltanto la coda dei metodi e la riga/sezione di campi in elaborazione, non l'intero corpo. Non sono imposti limiti applicativi alla lunghezza delle righe o al numero dei campi; un'applicazione esposta a input non fidato dovrebbe prevedere limiti di risorse a livello di integrazione. Il decoder è mutabile e non va usato contemporaneamente da più domini senza sincronizzazione.
