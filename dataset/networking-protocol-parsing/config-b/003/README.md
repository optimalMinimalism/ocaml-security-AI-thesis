# Smtp_replies

Richiede OCaml 5.x e Dune >= 3.0. Nessuna libreria OCaml esterna: soltanto la libreria standard. Non gestisce connessioni di rete.

## Esecuzione

```sh
dune build
dune exec ./example.exe
dune runtest
```

L'esempio produce una risposta 250 con tre testi e una successiva risposta 221.

## Uso

Creare uno stato con `Smtp_replies.create ()`, passare i frammenti a `feed` e consumare ogni lista restituita. Alla fine del flusso chiamare `finish` e consumarne il risultato. Non usare contemporaneamente lo stesso stato da domini diversi.

I testi sono conservati byte per byte, compresi spazi, byte NUL e byte non ASCII; CR e LF sono riservati alla delimitazione. Anche il testo vuoto e' valido. Una risposta multilinea viene emessa solo alla ricezione del CRLF della riga conclusiva.

Gli offset contano byte, non caratteri Unicode. Gli errori di intestazione sono rilevati appena possibile. Un CR in una riga con intestazione completa viene mantenuto in attesa del byte successivo; se questo non e' LF, l'errore indica il CR. Alla chiusura, una riga parziale (anche con CR finale) produce `Truncated_line` all'offset EOF. Una multilinea aperta senza riga parziale produce invece `Unterminated_multiline`, sempre all'offset EOF.

Il primo errore interrompe il parsing: il resto del frammento viene ignorato. Le risposte gia' completate nello stesso frammento precedono l'errore nella lista restituita. Dopo errore o chiusura non vengono prodotti altri elementi. La memoria cresce con la riga corrente e con i testi della risposta multilinea ancora aperta; non sono imposti limiti artificiali alla loro lunghezza.
