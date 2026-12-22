# Trajectory_player

Richiede OCaml 5.x e Dune 3.x. Usa soltanto la libreria standard OCaml; non servono librerie esterne.

Esecuzione:

```sh
dune exec ./example.exe
```

Output previsto:

```text
0 ms: posizione=0.00, stato=Ready
350 ms: posizione=2.50, stato=Running
900 ms: posizione=4.00, stato=Paused
1300 ms: posizione=7.00, stato=Running
1500 ms: posizione=1.00, stato=Running
3400 ms: posizione=0.00, stato=Finished
3500 ms: posizione=0.00, stato=Running
```

Gli istanti assoluti di tutte le chiamate a `handle` e `sample` devono essere non decrescenti per ogni istanza. Questo requisito è una precondizione dell'API. Le chiamate devono essere serializzate.

La pausa conserva il tempo di esecuzione raggiunto all'istante del comando. La ripresa imposta un nuovo istante di ancoraggio, escludendo tutta la pausa. Ogni chiamata aggiorna prima l'esecuzione: un comando Pause all'istante finale trova quindi lo stato Finished.

I tempi sono conservati come interi; solo il rapporto locale di interpolazione viene convertito in float. Il riferimento ha la precisione dell'aritmetica float OCaml. La ricerca dell'intervallo richiede O(log n), la creazione O(n), e i comandi O(1).
