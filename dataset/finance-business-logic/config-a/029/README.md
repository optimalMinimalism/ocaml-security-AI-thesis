# Liquidazione IVA

Requisiti: OCaml 5.x e Dune >= 3.0. Si usa soltanto la libreria standard OCaml; nessuna dipendenza OCaml esterna.

Dalla directory del progetto:

```sh
dune build
dune exec ./main.exe
```

L'esempio comprende tre periodi, una nota di credito su un acquisto detraibile al 50%, un debito iniziale di 100 centesimi e una soglia di 500 centesimi.

Risultati attesi, in centesimi:

| Periodo | Vendite | Acquisti detraibili | Credito iniziale | Debito iniziale | Saldo | Versamento | Credito riportato | Debito riportato |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 2026-01 | 400 | 50 | 0 | 100 | 450 | 0 | 0 | 450 |
| 2026-02 | 0 | -10 | 0 | 450 | 460 | 0 | 0 | 460 |
| 2026-03 | 100 | 0 | 0 | 460 | 560 | 560 | 0 | 0 |

Le colonne IVA rappresentano valori netti delle rettifiche del periodo e possono essere negative. La nota sull'acquisto riduce l'IVA detraibile nel proprio periodo, aumentando quindi il saldo.

Ogni documento di acquisto viene arrotondato separatamente al centesimo, con metà verso l'alto, comprese le note di credito. Non si arrotonda un totale aggregato e non si ricalcola la detraibilità del residuo della fattura.

Anche i periodi senza documenti producono un prospetto. L'ordine delle liste di documenti non deve essere cronologico; i riferimenti delle note sono risolti sull'intera lista delle fatture. Gli input non validi e gli overflow aritmetici generano Invalid_argument. Non vengono applicate ulteriori regole fiscali.
