# Sip_headers

Richiede OCaml 5.x e Dune >= 3.0. Il modulo usa esclusivamente la libreria standard OCaml: non servono librerie esterne. Dune è lo strumento di compilazione.

Eseguire l'esempio dalla directory del progetto:

```sh
dune exec ./example.exe
```

L'esempio interpreta una richiesta INVITE, conserva due occorrenze di Via (una scritta con l'alias `v`) e ricostruisce Subject come `Una chiamata di esempio`. I byte dopo la riga vuota vengono restituiti integralmente anche se Content-Length vale zero.

`Sip_headers.parse` restituisce una riga iniziale tipizzata, intestazioni normalizzate in ordine e `rest`. `Sip_headers.find_all message "Via"` restituisce tutti i valori di Via; anche `"v"` e `"V"` sono accettati.

Sono richiesti CRLF e una riga vuota conclusiva. Le richieste usano `metodo SP URI SP SIP/2.0`; le risposte usano `SIP/2.0 SP codice SP frase`. Per una frase vuota, lo spazio dopo il codice è comunque richiesto, ad esempio `SIP/2.0 200 \r\n`. La frase viene conservata senza eliminare spazi. Il codice deve contenere esattamente tre cifre.

I nomi delle intestazioni sono token SIP, convertiti in minuscolo ASCII. Gli alias v, f, t, i, m, l e c vengono espansi. Spazi e tabulazioni ai bordi dei valori e dei frammenti di continuazione vengono eliminati; ogni ripiegamento introduce uno spazio. Le virgole rimangono nel valore. Una riga contenente soltanto spazi o tabulazioni è una continuazione, non il separatore finale.
