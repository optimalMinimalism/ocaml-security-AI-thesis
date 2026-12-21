# Liveness

Richiede OCaml 5.x, dune >= 3.0 e yojson. Nessun'altra libreria è necessaria.

## Compilazione ed esecuzione

In un ambiente opam con OCaml 5.x:

```sh
opam install dune yojson
dune build
dune exec ./main.exe -- examples/minimal.json
```

Il risultato atteso è in `examples/minimal.expected.json`; la formattazione degli spazi può differire. L'eseguibile accetta esattamente un percorso, scrive il JSON su stdout e gli errori su stderr.

## API

```ocaml
let result =
  Liveness.analyze (Yojson.Basic.from_file "examples/minimal.json")
```

L'output contiene gli array `blocks` e `instructions`, ordinati per identificatore mediante `String.compare`, e `dead_assignments`, ordinato allo stesso modo. Ogni insieme di variabili è un array senza duplicati, ordinato lessicograficamente. L'ordine originale delle istruzioni viene preservato durante l'analisi, non nell'array di output.

USE e DEF sono calcolati in avanti; IN e OUT sono inizializzati all'insieme vuoto e aggiornati fino al punto fisso su tutti i blocchi, inclusi quelli non raggiungibili. Le informazioni per istruzione sono ricostruite all'indietro a partire da OUT. Un'assegnazione viene segnalata quando la destinazione non appartiene a live_after: non vengono eliminate istruzioni né ripetuta l'analisi dopo eliminazioni ipotetiche.

L'input viene controllato per tipi e campi richiesti, identificatori duplicati, esistenza dell'ingresso e dei successori. Gli errori di struttura producono `Invalid_argument` nell'API.
