# Constant_propagation

Implementazione per OCaml 5.x. Dipendenze: soltanto la libreria standard OCaml; Dune >= 3.0 come strumento di compilazione. Nessuna libreria esterna.

## Esecuzione

```sh
dune build
dune exec ./example.exe
dune runtest
```

Uso del modulo:

```ocaml
let result = Constant_propagation.analyze program
```

I tipi del programma e del risultato sono pubblici in `constant_propagation.mli`. `result.states` comprende ingresso e uscita di ogni blocco originale; `result.simplified` contiene il programma riscritto.

## Analisi

Una coda di lavoro propaga gli stati sugli archi eseguibili astrattamente. Lo stato irraggiungibile e' distinto dall'ambiente raggiungibile con variabili sconosciute. L'unione ignora i contributi irraggiungibili e conserva una costante soltanto quando tutti i contributi raggiungibili concordano.

Tutte le variabili sono sconosciute all'ingresso esterno. Tale contributo resta presente anche se il blocco iniziale ha predecessori. Gli stati crescono monotonamente nel reticolo finito: irraggiungibile, costante, sconosciuto. Se un confronto prima costante diventa sconosciuto, vengono propagati entrambi gli archi. Il procedimento termina anche in presenza di cicli.

La riscrittura avviene soltanto dopo il punto fisso, aggiornando l'ambiente dopo ogni singolo assegnamento. Le operazioni usano direttamente gli `int` OCaml. Non vengono inferite relazioni tra variabili o informazioni aggiuntive dalle condizioni: i confronti sono risolti quando entrambi gli operandi hanno valore costante.

## Esempio

L'esempio eseguibile stampa tutti gli stati e il programma semplificato. `?` indica un valore sconosciuto. Gli stati attesi sono:

```text
entry
  IN  {flag=?, p=?, x=?, y=?}
  OUT {flag=1, p=?, x=?, y=?}
dispatch
  IN  {flag=1, p=?, x=?, y=?}
  OUT {flag=1, p=?, x=?, y=?}
ten
  IN  {flag=1, p=?, x=?, y=?}
  OUT {flag=1, p=?, x=10, y=?}
twenty
  IN  {flag=1, p=?, x=?, y=?}
  OUT {flag=1, p=?, x=20, y=?}
merge
  IN  {flag=1, p=?, x=?, y=?}
  OUT {flag=1, p=?, x=?, y=?}
dead
  IN  irraggiungibile
  OUT irraggiungibile
```

Il confronto iniziale e' risolto; quello su `p` resta sconosciuto. Alla confluenza `x` diventa sconosciuta poiche' arrivano rispettivamente 10 e 20. Il blocco `dead` viene rimosso e non contribuisce alla confluenza.

Programma risultante:

```text
entry:
  flag := 1
  jump dispatch
dispatch:
  if p = 0 then ten else twenty
ten:
  x := 10
  jump merge
twenty:
  x := 20
  jump merge
merge:
  y := x + 4
  return y
```
