# Contatore energetico

Dipendenze: OCaml 5.x e Dune >= 3.0. Il codice usa soltanto la libreria standard OCaml; non servono librerie esterne.

Compilazione ed esecuzione:

```sh
dune build
dune exec ./esempio.exe
```

Output atteso:

```text
Periodo 1: assorbita=0.006944444 Wh, restituita=0.006944444 Wh, integrata=1000 ms, esclusa=4000 ms
Periodo vuoto: assorbita=0.000000000 Wh, restituita=0.000000000 Wh, integrata=0 ms, esclusa=0 ms
Periodo 2: assorbita=0.055555556 Wh, restituita=0.000000000 Wh, integrata=1000 ms, esclusa=0 ms
```

Gli stati sono immutabili: conservare il valore restituito da `aggiungi` e il nuovo stato restituito da `chiudi_periodo`.

Le durate sono interi non negativi esatti con rappresentazione astratta, stampabili mediante `durata_ms_in_stringa`. Questa scelta gestisce anche distanze fra timestamp che superano `Int64.max_int` e accumuli arbitrariamente grandi, nei limiti della memoria disponibile.

Le energie usano l'aritmetica `float`: sono soggette ad arrotondamento e possono raggiungere infinito se superano la capacita del tipo. L'energia restituita e sempre riportata come quantita positiva. Gli intervalli esclusi non producono energia.
