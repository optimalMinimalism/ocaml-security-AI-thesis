# Liveness

Requisiti: OCaml 5.x e Dune >= 3.0. Nessuna libreria esterna: soltanto la libreria standard OCaml, incluso `Set.Make(String)`.

Esecuzione:

```sh
dune exec ./demo.exe
```

Compilazione:

```sh
dune build
```

`demo.ml` mostra come costruire un valore `Liveness.func`, invocare `Liveness.analyze` e stampare il report con `Liveness.pp_report`.

L'esempio contiene il ciclo `loop -> body -> loop`, una biforcazione verso `body` oppure `exit` e l'assegnazione morta `entry:1` (`unused = 99`). Include anche un blocco irraggiungibile per mostrare i risultati di liveness assenti. La condizione della biforcazione viene solamente analizzata per i suoi usi: l'analizzatore non interpreta espressioni né esclude archi in base ai valori.

Il punto fisso parte da insiemi vuoti ed elabora soltanto i blocchi raggiungibili:

- `LIVE_OUT[b]` è l'unione dei `LIVE_IN` dei successori.
- `LIVE_IN[b] = USE[b] union (LIVE_OUT[b] - DEF[b])`.

USE include anche gli usi del terminatore non già definiti nel blocco. Nella scansione inversa delle istruzioni, gli usi del terminatore vengono aggiunti a LIVE_OUT prima di elaborare l'ultima istruzione. Pertanto LIVE_OUT di un Return resta vuoto, mentre il valore restituito è vivo prima del terminatore.

Predecessori e successori descrivono l'intero CFG, inclusi i blocchi irraggiungibili. I predecessori seguono l'ordine dei blocchi in input; i successori seguono l'ordine delle destinazioni nel terminatore, senza duplicati. Blocchi, istruzioni e assegnazioni segnalate conservano l'ordine originale. La stampa usa l'ordine lessicografico per le variabili.

Un risultato non vivo segnala solamente che la destinazione non appartiene all'insieme vivo subito dopo quell'istruzione. L'analisi non elimina istruzioni e considera anche gli usi nelle espressioni delle assegnazioni segnalate.
