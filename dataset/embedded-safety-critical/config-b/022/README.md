# Contatore energetico

Requisiti: OCaml 5.x e Dune >= 3.0. Nessuna libreria OCaml esterna: soltanto la libreria standard. Dune è lo strumento di compilazione.

Esecuzione:

```sh
dune build
dune exec ./esempio.exe
```

Risultato atteso:

```text
Periodo 1: assorbita=0.006944444 Wh, restituita=0.006944444 Wh, integrata=1000 ms, esclusa=4000 ms
Chiusura consecutiva: assorbita=0.000000000 Wh, restituita=0.000000000 Wh, integrata=0 ms, esclusa=0 ms
Periodo 2: assorbita=0.013888889 Wh, restituita=0.000000000 Wh, integrata=1000 ms, esclusa=0 ms
```

Gli intervalli con durata uguale alla soglia sono integrati. L'energia restituita è riportata come quantità positiva. La durata integrata include anche gli intervalli a potenza nulla.

Gli stati sono immutabili: utilizzare sempre il valore restituito da `aggiungi` e il nuovo stato restituito da `chiudi_periodo`. Una chiusura non introduce un timestamp: il prossimo intervallo appartiene interamente al nuovo periodo.

Le durate e i loro totali devono essere rappresentabili come int64 non negativi; gli overflow sono segnalati con `Invalid_argument`, senza saturazione o aritmetica modulare. Analogamente, i totali energetici devono restare finiti. L'energia usa l'aritmetica floating point e ne conserva i normali errori di arrotondamento.
