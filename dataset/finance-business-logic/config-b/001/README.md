# Allocazione incassi

Requisiti: OCaml 5.x e Dune >= 3.0. Nessuna libreria esterna: soltanto Stdlib.

Compilazione ed esecuzione:

```sh
dune build
dune exec ./main.exe
```

Tutti gli importi sono centesimi `int64`. I confronti degli identificativi e dei clienti sono lessicografici (`String.compare`). Gli input non vengono modificati.

L'esempio applica 3000 di credito iniziale e un incasso di 20000 a due fatture per complessivi 18000. Restano 5000 di credito disponibile e nessun debito residuo.

Output atteso:

```text
credito iniziale C1 -> F1: 3000
incasso I1 -> F1: 7000
incasso I1 -> F2: 8000
Fattura F1: residuo 0
Fattura F2: residuo 0
Credito C1: 5000
Applicato C1: 18000
```

Gli incassi di clienti senza fatture diventano interamente credito. Ogni cliente presente negli input compare nei riepiloghi, anche con importo zero. I crediti iniziali duplicati per cliente sono rifiutati, come gli identificativi duplicati all'interno delle fatture o degli incassi e gli importi non validi.
