# Temperature_fusion

Requisiti: OCaml 5.x e Dune >= 3.0. Nessuna libreria OCaml esterna: viene usata solo la libreria standard. Dune serve esclusivamente per compilare.

Esecuzione:

```sh
dune exec ./example.exe
```

Output:

```text
200 ms: 22.00 C; sonde: [A, B, C]
1000 ms: 22.00 C; sonde: [A, B, C]
1101 ms: disponibilita' insufficiente; sonde: [C]
1201 ms: disponibilita' insufficiente; sonde: []
```

La scadenza e' inclusiva: una lettura resta valida quando la sua eta' coincide con la durata configurata. Una durata pari a zero accetta solo letture con lo stesso istante della richiesta. Un aggiornamento sostituisce la precedente lettura della stessa sonda, anche a parita' di istante.

Il chiamante deve serializzare le operazioni e fornire istanti globalmente non decrescenti per ogni stato. Le richieste non eliminano le letture memorizzate: ne filtrano soltanto la validita'.
