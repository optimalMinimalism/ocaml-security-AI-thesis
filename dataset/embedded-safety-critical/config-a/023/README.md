# Ricevitore seriale

Requisiti: OCaml 5.x e Dune >= 3.0. L'unica libreria necessaria è la libreria standard di OCaml; non servono pacchetti OCaml aggiuntivi.

Compilazione ed esecuzione:

```sh
dune build
dune exec ./esempio.exe
```

La configurazione e i timestamp usano millisecondi di tipo `int64`. I timestamp degli eventi devono essere non decrescenti. Tutti i byte di un blocco hanno il timestamp del blocco.

Il ricevitore conserva uno stato immutabile. Il chiamante passa a ogni operazione lo stato restituito dalla precedente. `parziale` segnala qualsiasi messaggio iniziato e non ancora completato, inclusa un'intestazione incompleta.

La scadenza viene verificata prima di ogni `Blocco` e `Tick`. Alla scadenza viene scartato l'intero parziale; i byte del nuovo blocco vengono poi analizzati partendo dalla ricerca del marcatore. I byte già scartati non vengono rianalizzati. Un blocco vuoto non aggiorna l'istante dell'ultimo byte.

`Azzera` elimina il parziale e ne aggiunge i byte ai byte scartati, conservando tutti i contatori. I contatori sono `int64` e seguono l'aritmetica modulare standard di tale tipo in caso di overflow.

L'esempio ricostruisce un messaggio frammentato con `0xA5` nel payload, provoca una scadenza alla soglia esatta, riceve un messaggio vuoto e azzera un parziale.
