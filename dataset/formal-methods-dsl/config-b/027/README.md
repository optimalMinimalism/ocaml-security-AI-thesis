# Pianificatore temporale

Richiede OCaml 5.x, Dune >= 3.0 e Zarith.

```sh
opam install 'ocaml>=5.0' 'ocaml<6.0' 'dune>=3.0' zarith
dune build
dune exec ./example/main.exe
```

L'API è documentata in `lib/temporal_constraints.mli`. Tutte le distanze, i tempi e le somme dei pesi sono `Z.t`; gli indici dei grafi sono interi macchina.

## Esempio

L'eseguibile dichiara origine, inizio e fine. Impone inizio tra 2 e 5 e fine esattamente 3 unità dopo inizio. Gli intervalli restituiti sono:

- origine: [0, 0]
- inizio: [2, 5]
- fine: [5, 8]

L'assegnazione prodotta è origine=0, inizio=2, fine=5. Gli intervalli esprimono possibilità individuali: non tutte le combinazioni sono valide, perché fine deve restare inizio+3.

La variante aggiunge fine <= 4. Il ciclo stampato comprende tutti gli archi, compreso quello che torna al primo evento:

```text
origine -> fine, peso 4, vincolo scadenza
fine -> inizio, peso -3, vincolo durata
inizio -> origine, peso -2, vincolo inizio_min
Somma: -1
```

## Metodo

`Within(u,v,d)` diventa u -> v con peso d; `Before(u,v,d)` diventa v -> u con peso -d; `Exact` genera entrambi. Ogni arco conserva l'identificatore originale.

Bellman-Ford, inizializzato con tutti i potenziali a zero, verifica anche le componenti scollegate dall'origine. Un rilassamento al passaggio numero V permette di ricostruire un ciclo negativo attraverso i predecessori. In assenza di cicli negativi, i potenziali vengono traslati per fissare l'origine a zero.

La distanza minima origine -> evento dà l'estremo superiore. L'opposto della distanza minima evento -> origine dà quello inferiore; quest'ultima distanza si calcola sul grafo invertito. Un percorso assente produce l'infinito appropriato. Questi limiti sono esatti per sistemi di differenze; con pesi interi gli estremi finiti sono raggiungibili anche con assegnazioni intere. La traslazione non altera alcun vincolo.

Complessità: O(VE) operazioni aritmetiche e O(V+E) spazio, oltre alla dimensione degli interi arbitrari. Per eventi isolati diversi dall'origine l'intervallo è [-infinito, +infinito]. Un'origine assente, eventi duplicati, identificatori duplicati o riferimenti non dichiarati producono `Error`.
