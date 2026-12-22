# Trajectory_player

Requisiti: OCaml 5.x e Dune >= 3.0. Nessuna libreria esterna: soltanto la libreria standard OCaml.

Esecuzione:

```sh
dune exec ./example.exe
```

Output:

```text
Prima di Start: posizione=0.00 stato=Ready
Start: posizione=0.00 stato=Running
Interpolazione: posizione=5.00 stato=Running
Pause: posizione=7.50 stato=Paused
Durante la pausa: posizione=7.50 stato=Paused
Resume: posizione=7.50 stato=Running
Dopo la ripresa: posizione=10.00 stato=Running
Completamento: posizione=0.00 stato=Finished
Restart: posizione=0.00 stato=Running
Nuova interpolazione: posizione=5.00 stato=Running
```

`handle` e `sample` aggiornano la stessa istanza: tutti gli istanti assoluti forniti devono essere non decrescenti. Ogni chiamata aggiorna prima il tempo di esecuzione; un comando non applicabile non ha ulteriori effetti. Per esempio, una pausa richiesta quando la durata e' gia' trascorsa restituisce `Finished`.

La validazione distingue lista vuota, primo tempo diverso da zero, tempi non strettamente crescenti e posizioni non finite. Creazione O(n), campionamento e gestione comandi O(log n), memoria O(n). L'interpolazione usa l'aritmetica floating point standard.
