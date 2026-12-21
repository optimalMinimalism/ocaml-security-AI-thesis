# Modellatore di protocolli

Requisiti: OCaml 5.x e Dune >= 3.0. Nessuna libreria OCaml esterna: viene usata soltanto la libreria standard.

Esecuzione dell'esempio completo incluso in `main.ml`:

```sh
dune exec ./main.exe
```

Il modello usa `channel inbox capacity 1`, un mittente che invia `ping` e un ricevente che lo riceve. L'obiettivo è `receiver=done` con `inbox` vuoto e il limite è 10.

Risultato atteso: esplorazione `Complete`, tre configurazioni, due archi; completamento e obiettivo `Found` con due passi, stallo `Absent`.

Uso API:

```ocaml
let check source =
  match Protocol.parse source with
  | Error error -> Error error
  | Ok model ->
      Protocol.explore model
        ~goal:{ Protocol.process_states = ["receiver", "done"];
                empty_channels = ["inbox"] }
        ~max_configurations:10
```

Gli offset degli errori del sorgente sono offset di byte a partire da zero; gli errori degli argomenti API hanno `offset = None`. Stati e canali nelle configurazioni rispettano l'ordine di dichiarazione. Gli archi registrano tutti i passi incontrati, incluse transizioni parallele e autoanelli. In un rapporto interrotto le classificazioni sono comunque esatte per ciascuna configurazione scoperta; gli archi possono essere soltanto una parte di quelli uscenti. Le annotazioni finali non impediscono passi successivi.
