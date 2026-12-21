# Dosatore

Requisiti: OCaml 5.x e Dune >= 3.0. Librerie necessarie: soltanto la libreria standard OCaml; nessuna dipendenza esterna.

```sh
dune build
dune runtest
dune exec ./esempio.exe
```

L'esempio richiede 5 ml con rapporto 3/2 impulsi/ml, riceve 9 impulsi e conclude mostrando 6.00 ml. Gli impulsi in eccesso sono conservati.

Il chiamante esegue gli effetti restituiti nell'ordine della lista. Il modulo non controlla direttamente periferiche. `Dose_conclusa` segnala sia il completamento sia l'annullamento; il motivo è disponibile nella fotografia dello stato restituito.

I parametri non validi e gli overflow int64 producono `Invalid_argument`, senza modificare lo stato originale. Gli avvii positivi durante l'erogazione vengono rifiutati senza calcolare un nuovo obiettivo. Gli impulsi non negativi a valvola chiusa sono ignorati.
