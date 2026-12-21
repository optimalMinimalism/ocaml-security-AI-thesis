# Effect_engine

Richiede OCaml 5.x, Dune >= 3.0 e Yojson. Nessun'altra libreria è necessaria.

```sh
opam install 'ocaml>=5.0.0' 'dune>=3.0' yojson
dune build
dune exec ./main.exe -- example.json
```

Il risultato dell'esempio è riportato in `expected.json` (a meno della formattazione). Le funzioni `a` e `b` sono mutuamente ricorsive; `caller` chiama `a`. L'aggiornamento elimina la scrittura di `x` dal ciclo: tutte e tre le funzioni perdono tale effetto e il conflitto scompare.

API:

```ocaml
let result = Effect_engine.run (Yojson.Basic.from_file "example.json")
```

Ogni invocazione mantiene uno stato indipendente per tutte le fasi del documento. I blocchi irraggiungibili non contribuiscono agli effetti né agli indici delle chiamate. Ogni aggiornamento prepara prima tutti i nuovi corpi e indici, poi determina la chiusura inversa nell'unione dei grafi precedente e successivo. Soltanto i riepiloghi di questa chiusura vengono azzerati e ricalcolati; gli altri restano fissi. Gli insiemi crescono monotonicamente durante ogni nuovo calcolo, garantendo la terminazione anche con ricorsione. Un aggiornamento vuoto non ricalcola alcuna funzione.
