# Contact_panel

Richiede OCaml 5.x e Dune >= 3.0. Non richiede librerie esterne: usa soltanto la libreria standard di OCaml.

Compilazione ed esecuzione:

```sh
dune build
dune exec ./demo.exe
```

Output:

```text
Evento: start = true a 50 ms
Fotografia a 55 ms:
  start: confermato=true osservato=true pendente=false
  stop: confermato=true osservato=true pendente=false
```

L'esempio annulla un rimbalzo iniziato a 5 ms e terminato a 12 ms. Il successivo cambiamento inizia a 30 ms, conserva la propria scadenza anche dopo il campione identico a 40 ms e viene confermato da Advance con istante teorico 50 ms.

Lo stato è immutabile: ogni chiamata riuscita a `step` restituisce il nuovo stato e gli eventi. Una chiamata fallita non modifica lo stato passato. `snapshot` restituisce una lista ordinata per identificatore; un contatto può essere cercato con `List.find_opt`.

Gli istanti sono assoluti rispetto allo zero iniziale. Prima di applicare un campione vengono elaborate anche le conferme con scadenza esattamente uguale al suo istante. Una scadenza oltre `Int64.max_int` resta pendente: il modulo confronta il tempo trascorso senza sommare anticipatamente durata e istante iniziale.
