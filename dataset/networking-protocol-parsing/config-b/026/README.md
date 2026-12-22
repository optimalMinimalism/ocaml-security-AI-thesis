# Decoder RESP2 incrementale

Requisiti: OCaml 5.x e Dune >= 3.0. Nessuna libreria esterna: il decoder usa soltanto la libreria standard OCaml. Dune è lo strumento di compilazione.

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
feed 5: [Array([Bulk("foo"); Array([Integer(42); Bulk(null)]); Bulk("")]); Simple("OK")]
finish: OK
```

`Resp2.create ()` crea un decoder indipendente. Ogni `feed` restituisce tutti i valori di primo livello completati durante quella chiamata, in ordine; lo stato incompleto resta nel decoder. Non vengono aperte connessioni. Le lunghezze e le posizioni contano byte, non caratteri Unicode.

Gli errori espongono `position` (offset assoluto da zero) e `description`. Un byte inatteso viene indicato con il suo offset; errori relativi al valore numerico complessivo indicano l'inizio del campo numerico. Alla chiusura, una troncatura indica la posizione EOF, pari al numero di byte consumati. Gli interi sono decimali con segno opzionale e devono rientrare in int64; soltanto la lunghezza negativa -1 rappresenta un valore nullo.

Un errore è terminale: tutte le chiamate successive restituiscono lo stesso record di errore. Se una chiamata incontra un errore dopo aver completato altri valori, restituisce soltanto l'errore, come previsto dal tipo result; i valori già restituiti da chiamate precedenti restano validi.

`finish` riesce anche su un flusso vuoto ed è ripetibile. Dopo una chiusura riuscita, `feed ""` restituisce una lista vuota; un frammento non vuoto genera un errore terminale.

Le dimensioni sono limitate dalla rappresentazione OCaml: bulk fino a `Sys.max_string_length`, conteggi array e offset fino a `max_int`. Il decoder non prealloca in base alle lunghezze dichiarate, ma conserva i contenuti effettivamente ricevuti e i valori degli array incompleti. Come per le normali allocazioni OCaml, un esaurimento della memoria è un'eccezione del runtime, non un errore di formato RESP2.
