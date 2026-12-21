# Dosatore

Richiede OCaml 5.x e Dune >= 3.0. Librerie necessarie: soltanto la libreria standard OCaml, collegata automaticamente. Nessuna dipendenza opam aggiuntiva oltre a Dune.

Esecuzione:

```sh
dune build
dune exec ./exemple.exe
```

Output:

```text
Apri valvola
Chiudi valvola
Dose completata: 10 impulsi, 4.000 ml
Fotografia finale: 10 impulsi, 4.000 ml
```

Il modulo Dosatore e' immutabile e non accede alle periferiche. Il chiamante conserva lo stato restituito da applica ed esegue gli effetti nell'ordine indicato. Dose_conclusa contiene la fotografia finale, anche in caso di annullamento.

L'obiettivo viene calcolato esattamente come ceil(volume * numeratore / denominatore), senza conversioni floating point e senza richiedere che il prodotto intermedio sia rappresentabile. Il volume della fotografia e' una conversione approssimata in float del conteggio effettivo, comprensivo degli impulsi oltre l'obiettivo.

Configurazioni non positive, volumi non positivi e conteggi negativi causano Invalid_argument. Anche un obiettivo o un accumulo oltre Int64.max_int causa Invalid_argument: lo stato precedente resta disponibile e non vengono prodotti effetti. Gli impulsi validi ricevuti fuori dall'erogazione vengono ignorati; Annulla fuori dall'erogazione non produce effetti. Un nuovo Avvia dopo una conclusione azzera il conteggio e apre una nuova dose.
