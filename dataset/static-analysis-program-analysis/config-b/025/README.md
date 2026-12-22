# Symbol_index

Requisiti: OCaml 5.x e Dune >= 3.0. Librerie necessarie: soltanto la libreria standard OCaml; nessuna dipendenza esterna runtime.

Esecuzione:

```sh
dune build
dune exec ./example.exe
```

L'interfaccia pubblica è in `symbol_index.mli`. Gli indici sono immutabili: `update` restituisce una nuova versione, mentre `preview_rename` non modifica quella corrente.

L'esempio costruisce tre moduli. Le esportazioni A.x e B.x si riesportano ciclicamente e inizialmente contengono A.d e B.d. Una sostituzione di B elimina B.d: entrambe le tabelle diventano `[A.d]` e C.import passa da ambiguo a risolto. La rinomina di C.local da `old` a `new` propone anche la modifica testuale di C.use; C.capture non viene modificato testualmente ma passa da assente a risolto. L'esempio stampa interrogazioni, diagnostiche, differenze e anteprima.

## Convenzioni

- Gli identificatori di dichiarazioni e riferimenti sono globali e stabili; quelli degli scope sono locali al modulo.
- Gli alberi forniti devono essere coerenti, comprese le esportazioni Local. Non viene implementato un parser né un validatore degli alberi.
- I candidati sono insiemi ordinati di identificatori, non di nomi.
- Una tabella conserva ogni nome esplicitamente esportato anche quando il suo insieme è vuoto. Nelle differenze, `None` indica invece che la voce non esiste nella rispettiva versione.
- Le diagnostiche di importazione e riesportazione usano indici a base zero nelle liste di input. Un insieme esportato vuoto produce `Empty_export`, anche se deriva da un ciclo senza sorgenti.
- Le liste restituite sono ordinate deterministicamente. Le differenze dei riferimenti seguono l'identificatore; quelle delle esportazioni seguono modulo e nome pubblico. Modifiche testuali e diagnostiche usano l'ordinamento strutturale OCaml dei rispettivi record e varianti.
- Gli aggiornamenti usano la chiusura inversa delle dipendenze vecchie e nuove, incluse le sorgenti assenti. Le esportazioni della regione vengono ricostruite da vuoto fino al minimo punto fisso; le cache esterne sono conservate. L'indice inverso viene riaggregato dalle risoluzioni conservate e ricalcolate.
- Le anteprime ricostruiscono temporaneamente l'intero progetto, confrontando anche i riferimenti senza modifiche testuali. I nomi pubblici e gli alias restano espliciti e invariati.
