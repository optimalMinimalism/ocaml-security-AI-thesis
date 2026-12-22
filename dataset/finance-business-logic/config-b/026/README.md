# Ammortamenti

Requisiti: OCaml 5.x e Dune >= 3.0. Il codice usa esclusivamente la libreria standard OCaml: nessuna libreria esterna necessaria. Dune serve soltanto per la compilazione.

## Esecuzione

```sh
dune build
dune exec ./main.exe
```

L'esempio include PC, inattivo a dicembre 2025, e Stampante, dismessa a gennaio 2026. Gli importi sono sempre centesimi, senza conversioni floating point.

Risultati principali:

- PC: quote 3000 a novembre 2025, 0 a dicembre, 3000 a gennaio 2026 e 3000 a febbraio; valore finale 1000.
- Stampante: due quote da 1500, a novembre e dicembre 2025; gennaio 2026 escluso dal calendario. Valore alla dismissione: 2000.
- Anno 2025: ammortamento totale 6000, valore contabile finale totale 9000.
- Anno 2026: ammortamento totale 6000, valore contabile finale totale 1000. Stampante contribuisce zero al valore finale.

## Convenzioni

`Ammortamenti.calcola` restituisce `(esito, errore) result`; i tipi pubblici sono documentati in `ammortamenti.mli`. Tutte le strutture sono immutabili.

La quota ordinaria e `(costo - valore_residuo) / durata_mesi`; l'intero resto della divisione viene aggiunto all'ultima quota attiva. Anche un costo ammortizzabile nullo conserva la durata richiesta e le sospensioni.

La dismissione deve essere uguale o successiva all'inizio. Se coincide con l'inizio, il calendario e vuoto e il valore alla dismissione e il costo. Se segue il completamento, il valore alla dismissione e il residuo previsto.

I riepiloghi includono tutti gli anni dal primo inizio all'ultimo anno interessato da un calendario o da una dismissione. Il residuo di un piano completato resta nei successivi riepiloghi richiesti dagli altri cespiti, fino all'eventuale dismissione. Prima dell'inizio il cespite contribuisce zero; dall'anno di dismissione il suo valore di fine anno e zero. Le quote gia maturate non vengono eliminate. Ogni riepilogo comprende anche il dettaglio per identificativo.

Gli anni devono essere positivi e rappresentabili come `int`. I totali che superano `Int64.max_int` producono `Overflow_importi`, senza risultati parziali. Se un calendario richiede un mese successivo a dicembre dell'anno `max_int`, viene restituito `Limite_calendario`. Il dettaglio viene materializzato integralmente: il consumo di memoria dipende dal numero di mesi prodotti e dai riepiloghi richiesti.
