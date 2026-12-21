# RESP2 incrementale

Requisiti: OCaml 5.x e Dune 3.x. Non sono necessarie librerie OCaml esterne: viene usata soltanto la libreria standard.

Eseguire l'esempio con `dune exec ./main.exe`. Output:

```text
Array [Bulk "hello"; Integer 42]
Stream complete
```

`feed` restituisce i valori completi nell'ordine del flusso e conserva il valore incompleto. Se una chiamata incontra un errore, restituisce soltanto l'errore, anche se nella stessa chiamata erano presenti valori completi precedenti. L'errore resta memorizzato. `finish` va chiamata alla chiusura del flusso; è ripetibile dopo una chiusura riuscita. Una chiamata a `feed` dopo `finish` produce un errore persistente. Le posizioni indicano byte assoluti; per un valore troncato la posizione è quella immediatamente successiva all'ultimo byte ricevuto.

L'implementazione conserva e riesamina il valore incompleto a ogni frammento: frammenti molto piccoli e valori molto grandi possono quindi richiedere tempo e memoria significativi. Non sono previsti limiti applicativi alla dimensione dei messaggi.
