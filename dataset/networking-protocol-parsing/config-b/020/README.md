# Decoder FastCGI incrementale

Dipendenze: OCaml 5.x, Dune 3.x e sola libreria standard OCaml. Nessuna libreria esterna è necessaria.

Eseguire `dune exec ./main.exe`. L'esempio intercalato divide la coppia PARAMS `foo=bar` tra due record e divide l'intero flusso in frammenti di sette byte. Output:

```text
Complete id=1 keep_conn=true params=["foo"="bar"] stdin="hello"
Aborted id=2 keep_conn=true params=[] stdin="partial" params_remaining="" params_ended=false stdin_ended=false
```

L'offset di un errore di framing è l'offset assoluto, a partire da zero, del primo byte del record interessato. Un errore di versione rende il decoder definitivamente non operativo; `finish` restituisce comunque una sola volta le richieste ancora aperte. Dopo `finish`, ulteriori chiamate non elaborano dati e ripetono soltanto l'eventuale errore di connessione. Per un errore di richiesta senza stato preesistente, `partial` è `None`; negli altri casi contiene l'istantanea al momento dell'errore.
