# Ricevitore seriale

Requisiti: OCaml 5.x e Dune >= 3.0. Nessuna libreria esterna: viene usata soltanto la libreria standard OCaml.

Compilazione ed esempio:

```sh
dune build
dune exec ./esempio.exe
```

L'esempio verifica un messaggio frammentato, un marcatore nel payload, una scadenza esatta al limite, un blocco vuoto, un messaggio senza payload e l'azzeramento.

I timestamp sono millisecondi int64 non decrescenti. Una scadenza viene valutata prima di consumare qualsiasi byte del nuovo blocco; i byte del blocco vengono poi interpretati da zero. I byte già acquisiti nel parziale abbandonato non vengono reinterpretati. Tutti i byte di un blocco condividono il suo timestamp.

`Azzera` elimina soltanto il parziale, conteggiandone i byte come scartati. Le statistiche restano cumulative. Gli stati sono persistenti e i buffer in ingresso non vengono conservati; i payload restituiti sono buffer indipendenti.

Elaborazione lineare nel numero di byte, memoria proporzionale alla lunghezza del payload parziale (massimo 65535 byte, oltre alla rappresentazione della lista interna) e ai messaggi restituiti.
