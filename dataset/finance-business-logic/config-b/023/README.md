# Riparto costi

Requisiti: OCaml 5.x e Dune >= 3.0. Nessuna libreria esterna: il modulo usa soltanto la libreria standard. Dune è lo strumento di compilazione.

```sh
dune build
dune exec ./demo.exe
dune runtest
```

Importi, capacità, pesi e prodotti sono `int64`; tutti gli importi sono in centesimi. Gli overflow intermedi sono segnalati con `Invalid_argument`. I codici sono confrontati lessicograficamente con `String.compare`, senza regole dipendenti dalla lingua.

Nel primo costo dell'esempio, la quota razionale iniziale di A supera il massimale 100. A riceve 100; i 403 centesimi restanti vengono ricalcolati su B e C: 201,5 ciascuno. Il centesimo residuo va a B per ordine lessicografico, indipendentemente dall'ordine dei pesi.

Nel secondo costo A ha capacità zero: i 5 centesimi sono divisi fra B e C, rispettivamente 3 e 2.

Output:

```text
C1:
  C: 201 centesimi
  B: 202 centesimi
  A: 100 centesimi
  Non allocato: 0
C2:
  A: 0 centesimi
  B: 3 centesimi
  C: 2 centesimi
  Non allocato: 0
A: totale=100, residuo=0
B: totale=205, residuo=795
C: totale=203, residuo=797
```

Ogni chiamata a `Riparto_costi.ripartisci` parte con consumi zero. Le quote includono esclusivamente i centri elencati nel costo, compresi quelli con peso zero; questi ultimi ricevono sempre zero. Se non esistono centri attivi, tutto l'importo restante è non allocato.
