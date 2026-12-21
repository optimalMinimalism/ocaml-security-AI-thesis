# Modellatore di protocolli

Richiede OCaml 5.x e Dune >= 3.0. Usa soltanto la libreria standard OCaml; nessuna libreria esterna.

Esecuzione dalla directory del progetto:

```sh
dune exec ./main.exe
```

`main.ml` contiene il sorgente minimo richiesto e chiama:

```ocaml
let goal : Protocol.goal = {
  process_states = ["receiver", "done"];
  empty_channels = ["inbox"];
}

let result =
  match Protocol.parse source with
  | Error e -> Error e
  | Ok model -> Protocol.explore model ~goal ~max_configurations:10
```

Il rapporto dell'esempio contiene tre configurazioni e due archi. Lo stato è `Complete`; completamento e obiettivo sono `Found` con due passi, mentre lo stallo è `Absent`.

Le configurazioni e gli archi nel rapporto seguono rispettivamente l'ordine di scoperta e di esame. Le transizioni locali sono numerate da zero nell'ordine delle dichiarazioni `step`. I cammini contengono sempre una configurazione in più dei passi, anche quando il risultato è già soddisfatto nella configurazione iniziale.

Un rapporto `Interrupted` include le classificazioni di tutte le configurazioni scoperte. Gli archi comprendono soltanto i successori esaminati prima del primo nuovo successore che supererebbe il limite. Gli errori del sorgente riportano offset in byte a partire da zero; gli errori degli argomenti API hanno `offset = None`.
