# Irc_line

Richiede OCaml 5.x e Dune >= 3.0. Nessuna libreria esterna: soltanto la libreria standard OCaml. Dune è lo strumento di compilazione.

```sh
dune build
dune exec ./example.exe
```

L'esempio interpreta un PRIVMSG con tag, prefisso e parametro finale. Stampa separatamente il tag senza valore (`flag`) e quello con valore vuoto (`empty`), e conserva i due spazi in `Ciao,  mondo!`.

API: `Irc_line.parse : string -> (Irc_line.message, Irc_line.error) result`.

Le posizioni degli errori sono indici di byte nella stringa originale; un errore per campo mancante può indicare la fine della riga, prima dell'eventuale CRLF. Un parametro finale `:` produce la stringa vuota. Ordine e duplicati dei tag sono conservati. I comandi numerici vengono convertiti in interi; quelli testuali mantengono il testo originale. Non vengono imposti limiti di lunghezza o di numero dei parametri.
