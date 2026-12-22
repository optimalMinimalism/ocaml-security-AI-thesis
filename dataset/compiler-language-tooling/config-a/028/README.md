# Type_alias

Richiede OCaml 5.x e Dune >= 3.0. Usa soltanto la libreria standard di OCaml; nessuna dipendenza di runtime esterna.

Esecuzione dalla directory del progetto:

```sh
dune exec ./example.exe
```

L'esempio espande `Pair[List Int]` in un prodotto di due liste di interi, segnala il ciclo chiuso `A -> B -> A`, restituisce un errore per la richiesta di `A` e continua a normalizzare le richieste successive. `Pair[Param "free"]` conserva la variabile libera in entrambe le posizioni.

`Type_alias.normalize declarations requests` restituisce le diagnostiche delle dichiarazioni e un risultato per ciascuna richiesta, nello stesso ordine delle richieste. Ogni risultato riuscito e completamente privo di `Alias`.

La validazione locale visita tutte le dichiarazioni e tutti gli argomenti, anche quelli inutilizzati. Il grafo delle dipendenze comprende ogni riferimento sintattico a un alias conosciuto, anche quando il riferimento ha arita errata o compare dentro un argomento. Tarjan individua le componenti fortemente connesse; per ciascuna componente ciclica viene emesso un solo percorso chiuso rappresentativo. Tutti i membri della componente sono comunque non espandibili.

Le diagnostiche sono raggruppate secondo l'ordine delle dichiarazioni: prima gli errori locali in visita preorder da sinistra a destra, poi l'eventuale ciclo assegnato alla prima dichiarazione della componente. Una dichiarazione senza errori locali e fuori dai cicli riporta il primo errore transitivo incontrato espandendo il corpo. Le richieste restituiscono il primo errore incontrato. Gli argomenti sono normalizzati da sinistra a destra prima della sostituzione; un alias gia riconosciuto come non espandibile produce immediatamente la propria diagnostica.

Il campo `name` identifica il nome coinvolto, `chain` il contesto che conduce all'errore. Per un ciclo, `Cyclic_dependency` contiene anche il percorso chiuso rappresentativo della componente, che puo iniziare da un membro diverso da quello raggiunto dalla richiesta.

I nomi delle dichiarazioni devono essere univoci e i parametri di ciascuna dichiarazione distinti, come previsto dal contratto di input. L'implementazione e ricorsiva e materializza i tipi espansi: profondita estreme possono esaurire lo stack e alias che duplicano i parametri possono produrre output esponenzialmente grandi.
