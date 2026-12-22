# Decoder RESP2 incrementale

Requisiti: OCaml 5.x e Dune >= 3.0. Nessuna libreria OCaml esterna: viene usata soltanto la libreria standard. Dune è lo strumento di compilazione.

Esecuzione:

```sh
dune exec ./main.exe
```

Output:

```text
feed 1: []
feed 2: []
feed 3: []
feed 4: []
feed 5: [Array([Simple("OK"); Bulk("hello"); Array([Integer(42); Bulk(null)])]); Simple("NEXT")]
finish: Ok ()
```

Ogni `feed` restituisce tutti i valori di primo livello completati durante quella chiamata, in ordine. Il decoder conserva lo stato dei valori incompleti, compresi gli array annidati. I byte bulk vengono letti secondo la lunghezza dichiarata e possono includere NUL, CR e LF.

`Bulk None` e `Array None` rappresentano i valori nulli; `Bulk (Some "")` e `Array (Some [])` rappresentano i valori vuoti.

Le posizioni degli errori sono offset assoluti in byte, a partire da zero. Gli errori di carattere indicano il byte errato; gli errori numerici di intervallo indicano l'inizio del numero. Un valore troncato indica la posizione della fine del flusso, ossia il numero di byte ricevuti.

Gli interi devono rientrare in int64. Le lunghezze bulk devono rientrare in `Sys.max_string_length`; quelle degli array in `max_int`. Il decoder non prealloca l'intera lunghezza dichiarata.

Dopo un errore, tutte le chiamate successive restituiscono lo stesso errore. Se una chiamata contiene valori completi seguiti da un errore, il risultato della chiamata è `Error`: quei valori non vengono restituiti. I valori restituiti dalle chiamate precedenti restano validi.

`finish` accetta anche un flusso vuoto ed è ripetibile dopo il successo. Dopo una chiusura riuscita, `feed ""` restituisce `Ok []`; un frammento non vuoto produce un errore persistente.
