# Temperature_fusion

Requisiti: OCaml 5.x e Dune >= 3.0. L'unica libreria usata dal modulo è Stdlib, inclusa in OCaml; non servono librerie esterne. Dune è lo strumento di compilazione.

Eseguire dalla directory del progetto:

```sh
dune build
dune exec ./example.exe
```

Output previsto:

```text
10 ms: 22.00 °C; sonde [A, B, C]
105 ms: 31.00 °C; sonde [B, C]
106 ms: disponibilità insufficiente; sonde [C]
111 ms: disponibilità insufficiente; sonde []
```

A 105 ms la lettura di B ha esattamente 100 ms ed è ancora valida. A 106 ms rimane soltanto C. A 111 ms tutte le letture sono scadute.

`update` conserva l'ultima lettura ricevuta per ciascuna sonda. `estimate` usa soltanto quelle ancora valide. Una durata pari a zero ammette esclusivamente letture con lo stesso istante della richiesta. Gli istanti devono essere non decrescenti tra tutte le operazioni su una stessa istanza; più operazioni allo stesso istante sono ammesse. Le chiamate devono essere serializzate.
