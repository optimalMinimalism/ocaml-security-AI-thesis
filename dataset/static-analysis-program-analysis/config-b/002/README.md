# Esploratore di dominatori e cicli naturali

Richiede OCaml 5.x, Dune >= 3.0 e Yojson. Usa soltanto la libreria standard e Yojson.Basic.

## Installazione, compilazione ed esecuzione

In un ambiente opam con OCaml 5.x:

```sh
opam install dune yojson
dune build
dune exec ./main.exe -- example.json
```

Il risultato dell'esempio è riportato in `expected.json` (a meno della formattazione).

## API

```ocaml
let result = Loops.analyze (Yojson.Basic.from_file "example.json")
```

Collegare la libreria locale `cfg_loops` e `yojson` nella stanza Dune del chiamante. Il modulo espone `Loops.analyze : Yojson.Basic.t -> Yojson.Basic.t`.

Gli identificatori sono stringhe. `dominators` e `immediate_dominators` sono oggetti indicizzati per identificatore del blocco raggiungibile. `back_edges` contiene oggetti con `source` e `target`. Gli archi duplicati nell'input sono trattati come un unico arco.

Gli insiemi e le chiavi dei risultati sono ordinati tramite `String.compare`. Gli archi sono ordinati per `(source, target)`, i cicli per `header` e i contenimenti per `(inner, outer)`. I blocchi non raggiungibili compaiono solo in `unreachable`.

Il calcolo dei dominatori usa un punto fisso su insiemi, senza richiedere blocchi di uscita. I cicli naturali vengono costruiti tramite predecessori del solo sottografo raggiungibile, fermandosi all'intestazione; gli autoarchi producono inizialmente un singleton. I cicli sono poi uniti per intestazione. Il contenimento confronta tutte le coppie di insiemi risultanti: include i contenimenti transitivi ed esclude insiemi uguali.

Gli input non validi sollevano `Invalid_argument`; l'eseguibile segnala gli errori su stderr e termina con codice 1 (2 per argomenti errati).
