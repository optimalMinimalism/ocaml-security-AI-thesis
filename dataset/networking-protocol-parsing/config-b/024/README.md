# Sip_headers

Richiede OCaml 5.x e Dune >= 3.0. Nessuna libreria esterna: il modulo usa soltanto la libreria standard; Dune serve per compilazione ed esecuzione.

```sh
dune build
dune exec ./example.exe
dune runtest
```

L'API pubblica è in `sip_headers.mli`. `parse` conserva ordine e duplicati delle intestazioni; `find_all` normalizza anche gli alias compatti della ricerca. `rest` contiene tutti i byte successivi alla prima riga vuota, senza applicare Content-Length.

Le richieste usano un singolo spazio fra metodo, URI e SIP/2.0. La frase della risposta viene conservata esattamente dopo lo spazio che segue il codice; è accettato anche un codice senza spazio successivo, come frase vuota. Non vengono interpretati URI, frasi o valori delle intestazioni, né validata semanticamente la presenza di intestazioni obbligatorie SIP.

Gli errori indicano la riga fisica, contando anche le continuazioni. Se manca la riga vuota finale, viene indicata la riga in cui era attesa.
