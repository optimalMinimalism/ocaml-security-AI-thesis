# Liquidazione IVA

Requisiti: OCaml 5.x e Dune >= 3.0. Nessuna libreria esterna: il modulo usa esclusivamente la libreria standard. Dune è lo strumento di compilazione.

Esecuzione:

```sh
dune build
dune exec ./main.exe
```

L'esempio comprende tre periodi consecutivi, un debito iniziale rinviato di 200 centesimi e una nota su un acquisto detraibile al 50%. Gennaio riporta 599 centesimi di debito; febbraio versa 1150 centesimi. Marzo, senza documenti, produce comunque un prospetto a zero.

Ogni documento di acquisto viene arrotondato separatamente: 201 al 50% dà 101; la nota di 101 al 50% rettifica 51 nel proprio periodo. Non si ricalcola la detrazione sul residuo della fattura.

`Liquidazione_iva.calcola` valida gli input e solleva `Liquidazione_iva.Erreur` per dati invalidi o overflow, inclusi quelli intermedi. Gli importi sono `int64`; vendite e acquisti aggregati possono essere negativi per effetto delle note. Non vengono applicate altre regole fiscali.
