# Segnalatore

Requisiti: OCaml 5.x e Dune >= 3.0. Librerie necessarie: soltanto la libreria standard OCaml, collegata automaticamente. Nessuna dipendenza esterna a runtime.

```sh
dune build
dune runtest
dune exec ./esempio.exe
```

Output dell'esempio:

```text
0 ms: base RGB(255,0,0)
250 ms: avviso RGB(255,255,0)
549 ms: avviso RGB(255,255,0)
550 ms: base RGB(0,255,0)
600 ms: nessuna RGB(0,0,0)
```

`applica` restituisce un nuovo stato immutabile e il colore da inviare al driver. Occorre conservare lo stato restituito e chiamare `Aggiorna` quando serve aggiornare il pannello: il modulo non avvia timer. Il tempo della segnalazione base continua durante l'avviso.

Le durate sono `int64` positivi. I timestamp possono occupare tutto l'intervallo signed `int64`, purché non decrescano. I calcoli gestiscono anche differenze temporali e somme delle durate superiori a `Int64.max_int`, senza imporre limiti aggiuntivi alla lunghezza del ciclo.
