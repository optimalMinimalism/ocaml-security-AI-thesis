# Pattern_coverage

Requisiti: OCaml 5.x e Dune >= 3.0. Nessuna libreria esterna: il modulo usa soltanto la libreria standard OCaml.

Dalla directory del progetto:

```sh
dune exec ./main.exe
```

Output:

```text
Clausola 0: nuove=[(False, False); (True, True)]; irraggiungibile=false
Clausola 1: nuove=[]; irraggiungibile=true
Clausola 2: nuove=[(False, True)]; irraggiungibile=false
Mancanti: [(True, False)]
Esaustivo: false
```

`Pattern_coverage.analyze` restituisce `Ok report` oppure `Error { message }`. Tutte le dichiarazioni e tutte le clausole vengono validate prima di enumerare il prodotto, comprese le clausole eventualmente irraggiungibili. Un pattern valido ma contraddittorio con le uguaglianze non è un errore: semplicemente non riconosce tuple.

Il prodotto viene enumerato esplicitamente; non viene imposto un limite artificiale di 4096 tuple. Ogni clausola partiziona soltanto le tuple ancora mancanti, mantenendo l'ordine lessicografico originale. I report contengono quindi esclusivamente le tuple riconosciute per la prima volta.
