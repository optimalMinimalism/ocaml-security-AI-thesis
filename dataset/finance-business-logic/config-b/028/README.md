# Preventivi

Requisiti: OCaml 5.x e Dune >= 3.0. Nessuna libreria esterna: soltanto la libreria standard OCaml.

Esecuzione dalla directory del progetto:

```sh
dune exec ./main.exe
```

Tutti gli importi sono centesimi. Quantità e importi sono `int64`; sconti e aliquote sono `int` in punti base. Gli identificativi sono stringhe univoche, confrontate lessicograficamente per risolvere i pareggi.

L'esempio usa aliquote del 10% e del 20%. I netti sono entrambi 100 centesimi: la consegna di un centesimo produce due quote inferiori pari a zero e resti uguali. Il centesimo residuo viene assegnato ad A.

Output:

```text
A: lordo=100 netto=100 consegna=1 imponibile=101 imposta=10 totale=111
B: lordo=100 netto=100 consegna=0 imponibile=100 imposta=20 totale=120
Aliquota 1000 pb: imponibile=101 imposta=10 totale=111
Aliquota 2000 pb: imponibile=100 imposta=20 totale=120
Totale generale: imponibile=201 imposta=30 totale=231
```

Gli sconti sono applicati in sequenza, arrotondando dopo ciascuno. L'imposta è arrotondata per riga; i riepiloghi sommano esclusivamente gli importi già calcolati. Se tutti i netti sono zero, ogni riga riceve peso uno nella ripartizione.

I calcoli monetari e i prodotti intermedi usano `int64` con controlli preventivi: un prodotto intermedio non rappresentabile restituisce `Error (Overflow ...)`, anche quando una successiva divisione potrebbe ridurne il valore. Nessuna eccezione applicativa viene esposta da `calcola`. Una richiesta vuota con consegna zero produce riepiloghi vuoti e totali zero.
