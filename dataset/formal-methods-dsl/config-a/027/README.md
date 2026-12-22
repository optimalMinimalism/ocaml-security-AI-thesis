# Vincoli temporali

Dipendenze: OCaml 5.x, Dune >= 3.0 e Zarith >= 1.12.

Dalla radice del progetto:

```sh
opam install . --deps-only
opam exec -- dune build
opam exec -- dune exec ./example/main.exe
```

L'eseguibile usa `Temporal_constraints.analyze` con gli eventi `origine`, `inizio` e `fine`. Il primo sistema fissa l'inizio a 2 e la durata tra 3 e 7. Restituisce un'assegnazione valida e gli intervalli:

```text
origine: [0, 0]
inizio: [2, 2]
fine: [5, 9]
```

La variante aggiunge una durata massima di 1. Il ciclo restituito comprende questi archi consecutivi, eventualmente con una diversa rotazione iniziale:

```text
fine -> inizio, peso -3, vincolo durata_minima
inizio -> fine, peso 1, vincolo durata_impossibile
Somma: -2
```

Il secondo arco chiude il ciclo. Sommando le due disuguaglianze si ottiene `0 <= -2`, quindi il sistema è incompatibile.

## Semantica e algoritmo

`Within(u,v,d)` diventa l'arco `u -> v` di peso `d`; `Before(u,v,d)` diventa `v -> u` di peso `-d`; `Exact` genera entrambi. Ogni arco conserva l'identificatore originale.

Bellman-Ford con distanze iniziali tutte nulle rileva cicli negativi anche nelle componenti scollegate dall'origine. In assenza di tali cicli, le distanze formano un'assegnazione valida; sottrarre il valore dell'origine a tutti i tempi fissa l'origine a zero.

Il massimo consentito per un evento è la distanza minima dall'origine all'evento. Il minimo consentito è l'opposto della distanza minima dall'evento all'origine, calcolata sul grafo invertito. Un percorso mancante produce rispettivamente `Pos_infinity` o `Neg_infinity`. Gli estremi finiti sono raggiungibili individualmente e gli intervalli contengono tutti e soli i tempi interi possibili per il singolo evento. Le scelte per eventi diversi restano soggette ai vincoli comuni.

Gli eventi e gli identificatori dei vincoli devono essere distinti nei rispettivi elenchi; l'origine e tutti gli eventi citati devono essere dichiarati. Le violazioni restituiscono `Error` con un messaggio descrittivo.

Con n eventi e m archi, le tre esecuzioni di Bellman-Ford richiedono O(n*m) operazioni aritmetiche e O(n+m) memoria, oltre alle mappe di validazione. Il costo delle operazioni Zarith dipende dalla dimensione degli interi. Nessun valore temporale viene convertito in un intero macchina.
