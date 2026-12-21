# Contabilità commesse

## Dipendenze ed esecuzione

Richiede OCaml 5.x e Dune >= 3.0. Il codice usa soltanto la libreria standard OCaml; nessuna libreria esterna.

```sh
opam install 'ocaml>=5.0' 'dune>=3.0'
dune build
dune exec ./demo.exe
```

Il modulo pubblico è `Contabilita_commesse`. `inizializza` valida il portafoglio e solleva `Invalid_argument` per input iniziali invalidi. `applica` restituisce un nuovo stato e l'esito, oppure un errore funzionale. Lo stato è astratto e immutabile: se il comando fallisce si conserva semplicemente il precedente valore. `consulta_periodo` restituisce solo chiusure archiviate, senza ricalcolarle con i valori correnti.

Ogni revisione sostituisce simultaneamente contratto e stima. Il completamento blocca immediatamente costi, fatture e revisioni, ma il riconoscimento del ricavo residuo avviene alla chiusura. I periodi successivi conservano la commessa completata senza nuovi movimenti. Le righe dei riepiloghi sono ordinate per codice. Anche un portafoglio vuoto è ammesso.

Gli importi stampati sono centesimi; P indica il periodo e C il cumulato. L'avanzamento è una frazione non necessariamente ridotta, limitata a uno; per una commessa completata è 1/1. L'arrotondamento è al centesimo con metà verso l'alto, senza virgola mobile. Eventuali overflow di prodotti, somme o risultati monetari restituiscono `Superamento_limiti_int64` senza modificare lo stato.

## Esempio incluso

- Periodo 1: A riconosce 50.000 e B 15.000; il maturato non fatturato totale è 45.000.
- Periodo 2: l'ultima revisione di A porta il ricavo cumulato a 20.000, generando ricavi di periodo pari a -30.000. B fattura anticipatamente 45.000 e presenta un anticipo di 30.000.
- Periodo 3: B registra costo e fattura finali prima del completamento; riconosce altri 45.000, raggiungendo l'intero contratto di 60.000.

Il programma stampa le tre chiusure, consulta e ristampa la prima e contiene verifiche automatiche su immutabilità, errori di fase, definitività del completamento, periodi successivi senza movimenti e arrotondamento a metà centesimo.
