# Pattern_coverage

Requisiti: OCaml 5.x e Dune >= 3.0. Il codice usa soltanto la libreria standard di OCaml; non servono librerie esterne.

Dalla directory del progetto:

```sh
dune exec ./main.exe
```

Output dell'esempio:

```text
Clausola 0: nuove=[(False, False); (True, True)]; irraggiungibile=false
Clausola 1: nuove=[]; irraggiungibile=true
Clausola 2: nuove=[(False, True)]; irraggiungibile=false
Mancanti: [(True, False)]
Esaustivo: false
```

La prima clausola impone l'uguaglianza tra le due posizioni. La seconda non aggiunge tuple. L'ultima copre soltanto `(False, True)`, lasciando mancante `(True, False)`.

`Pattern_coverage.analyze` restituisce `Ok report` oppure `Error error`. Tutte le dichiarazioni e tutte le clausole vengono validate prima di enumerare il prodotto, comprese le clausole che risulterebbero irraggiungibili. `string_of_error` produce un messaggio descrittivo.

Le liste di tuple conservano l'ordine lessicografico definito dall'ordine dei costruttori. Le uguaglianze sono congiuntive e consentite soltanto tra posizioni con lo stesso nome di tipo. Uguaglianze ripetute o di una posizione con se stessa sono ammesse. I nomi dei costruttori possono essere condivisi da tipi distinti.

L'implementazione enumera esplicitamente il prodotto cartesiano ed e' destinata a input con al massimo 4096 tuple possibili. Non impone un limite aggiuntivo. Una lista vuota di clausole restituisce l'intero prodotto come mancante.
