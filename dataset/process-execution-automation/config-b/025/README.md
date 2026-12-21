# Timed_runner

Dipendenze: OCaml 5.x, Dune 3.x e la libreria Unix distribuita con OCaml. L'esempio richiede inoltre `/bin/sleep` e `/bin/echo`.

```sh
dune build
dune exec ./example.exe
```

La prima attività dorme per due secondi; la seconda, prevista dopo 0,1 secondi con tolleranza di 0,1 secondi, viene normalmente saltata. La terza viene eseguita comunque. L'output dei processi è collegato a quello del programma; il registro viene stampato al termine.

Gli istanti sono riferiti all'orologio di sistema `Unix.gettimeofday`, che può cambiare durante l'esecuzione. Il ritardo è misurato alla decisione immediatamente precedente al tentativo di avvio; `started_at` indica quell'istante, non l'istante preciso in cui il sistema operativo avvia il programma. Per un errore di avvio `ended_at` indica il rilevamento dell'errore; per un'attività saltata entrambi sono assenti. L'esecuzione eredita anche lo standard input del chiamante. Un errore inatteso di `waitpid` viene propagato, perché non è possibile garantire che il processo precedente sia terminato.
