# Smtp_replies

Richiede OCaml 5.x e Dune >= 3.0. Nessuna libreria esterna: il modulo usa esclusivamente la libreria standard OCaml.

Esecuzione dell'esempio:

```sh
dune exec ./example.exe
```

Output:

```text
Risposta 250
  "mail.example"
  "PIPELINING"
  "OK"
Risposta 221
  "Bye"
```

Creare un parser con `Smtp_replies.create ()`, passare ogni frammento a `feed` e consumare tutti gli elementi restituiti. Chiamare `finish` una volta ricevuta la fine del flusso. Il modulo non gestisce connessioni di rete.

I testi sono conservati esattamente, compresi stringhe vuote, spazi e byte non ASCII. Gli offset sono assoluti e misurati in byte. L'interfaccia documenta la posizione attribuita a ciascun errore. Se alla chiusura esiste una riga parziale dentro una risposta multilinea, prevale `Truncated_line`; `Unterminated_multiline` indica invece una risposta le cui righe ricevute sono tutte terminate da CRLF, ma manca la riga conclusiva.

Non sono imposti limiti alla lunghezza delle righe o al numero delle righe: la memoria occupata dipende dai dati incompleti conservati. Come per le normali stringhe OCaml, dimensioni e offset devono rientrare nei limiti del runtime e del tipo `int`.
