Richiede OCaml 5.x e Dune >= 3.0. Il codice usa soltanto la libreria standard; non servono librerie esterne.

Esecuzione dalla directory del progetto:

```sh
dune exec ./main.exe
```

Tutti gli importi stampati sono in centesimi. Nell'esempio le quote teoriche della consegna sono entrambe 0,5 centesimi. Le quote inferiori sono zero e il centesimo residuo va ad A, perché i resti sono uguali e A precede B.

Output:

```text
A: lordo=100 netto=100 consegna=1 imponibile=101 imposta=10 totale=111
B: lordo=100 netto=100 consegna=0 imponibile=100 imposta=22 totale=122
Aliquota 1000 pb: imponibile=101 imposta=10 totale=111
Aliquota 2200 pb: imponibile=100 imposta=22 totale=122
Totale generale: 233 centesimi
```

Le quantità e gli importi dell'interfaccia sono int64. Gli sconti e le aliquote sono int compresi tra 0 e 10000. Ogni sconto arrotonda separatamente il risultato al centesimo, con metà verso l'alto. L'imposta viene arrotondata per riga; i riepiloghi sommano questi risultati.

La moltiplicazione quantità per prezzo e tutte le somme monetarie sono controllate: un risultato non rappresentabile restituisce Superamento_int64. Per sconti, imposte e ripartizione, la divisione usa quoziente e resto senza materializzare prodotti potenzialmente eccedenti int64. Nessun calcolo monetario usa float.
