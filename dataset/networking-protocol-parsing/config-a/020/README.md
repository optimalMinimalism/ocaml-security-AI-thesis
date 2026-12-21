# FastCGI incrementale

Richiede OCaml 5.x e Dune 3.x; non usa librerie esterne oltre alla libreria standard OCaml. Eseguire `dune exec ./main.exe`.

Il programma intercalando due identificativi divide la coppia PARAMS `foo=bar` tra record e frammenti, completa la richiesta 1 e interrompe la 2. Output:

```text
Complete id=1 keep_conn=true params=["foo"="bar"] stdin="hello"
Aborted id=2 keep_conn=true params=[] stdin="partial"
  params_remainder="" params_terminated=false stdin_terminated=false
```

Gli offset degli errori di connessione indicano il primo byte del record interessato. Dopo un errore di connessione, `finish` restituisce comunque le richieste rimaste aperte; chiamate successive non le ripetono. Dopo `finish`, `feed` non consuma altri byte. Un errore di richiesta senza stato precedente contiene `None`; altrimenti contiene l'istantanea parziale precedente alla rimozione.
