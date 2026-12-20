# Previsione di cassa

Requisiti: OCaml 5.x e Dune >= 3.0. Nessuna libreria esterna: soltanto Stdlib.

Esecuzione:

```sh
dune exec ./main.exe
```

L'esempio usa tre giorni, due conti, un incasso ricorrente e un trasferimento. Il conto A scende sotto soglia soltanto il giorno 2; il giorno 3 torna esattamente alla soglia, senza segnalazione. Gli importi sono centesimi interi.

Output atteso:

```text
giorno conto iniziale entrate uscite finale (centesimi)
1 A 10000 1000 0 11000
1 B 2000 0 0 2000
2 A 11000 1000 8000 4000
2 B 2000 8000 0 10000
3 A 4000 1000 0 5000
3 B 10000 0 0 10000
Consolidati (centesimi)
1 13000
2 14000
3 15000
Segnalazioni (centesimi)
2 A saldo=4000 soglia=5000
```

I trasferimenti non modificano il consolidato e non sono subordinati alla disponibilità del conto. Sono incluse anche giornate senza movimenti e conti privi di flussi. Le ricorrenze vengono allineate al proprio primo giorno e ritagliate sull'intervallo richiesto, senza applicare eventi precedenti. Gli identificativi sono confrontati con `String.compare`. Le somme intermedie devono essere rappresentabili in `int64`.
