# Piano degli ammortamenti

Requisiti: OCaml 5.x e Dune >= 3.0. Si usa esclusivamente la libreria standard di OCaml; non sono necessarie librerie esterne. Dune serve per compilare il progetto.

Esecuzione:

```sh
dune exec ./main.exe
```

L'esempio include il cespite A con dicembre 2025 inattivo e il cespite B dismesso a febbraio 2026. A riceve tre quote: 3000, 3000 e 3001 centesimi, terminando a febbraio 2026. B riceve due quote da 1000 centesimi, a dicembre e gennaio; febbraio e' escluso. Il suo valore alla dismissione e' 10000 centesimi.

I totali annuali attesi sono:

| Anno | Ammortamento, centesimi | Valore contabile a fine anno, centesimi |
| --- | ---: | ---: |
| 2025 | 4000 | 18001 |
| 2026 | 7001 | 1000 |

I riepiloghi includono tutti gli anni dal primo mese iniziale fino all'ultimo completamento o all'ultima dismissione dichiarata. Ogni riepilogo contiene anche il dettaglio annuale dei singoli cespiti. Il valore di un cespite completato resta pari al valore residuo negli anni successivi inclusi nell'orizzonte. Per un cespite dismesso, il valore di fine anno e' assente a partire dall'anno della dismissione, mentre le quote gia' maturate restano nel totale.

Se la dismissione e' successiva al completamento, il calendario termina al completamento e il valore alla dismissione coincide con il valore residuo. Se coincide con l'inizio, il calendario e' vuoto e il valore alla dismissione coincide con il costo.

Gli input sono immutabili. Gli identificativi devono essere univoci; una dismissione precedente all'inizio viene rifiutata. I mesi inattivi duplicati sono deduplicati e quelli fuori dal calendario non hanno effetto. Anche con costo ammortizzabile nullo vengono contabilizzati i mesi della durata prevista. Gli overflow degli importi e del calendario sono restituiti tramite il tipo errore.
