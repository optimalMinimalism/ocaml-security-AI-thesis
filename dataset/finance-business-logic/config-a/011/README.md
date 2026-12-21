Richiede OCaml 5.x e Dune 3.x; non servono librerie esterne. Eseguire `dune exec ./esempio.exe`.

Risultato atteso:

```text
Articolo A
Consumo 3 (scarico): 800 centesimi
  Lotto 1: 5 x 100 = 500
  Lotto 2: 2 x 150 = 300
Consumo 4 (diminuzione): 150 centesimi
  Lotto 2: 1 x 150 = 150
Residuo lotto 2: 1 x 150
Totale consumi: 950; valore finale: 150 centesimi
```

I carichi a quantità zero non lasciano lotti residui. Uno scarico a quantità zero produce un consumo senza prelievi. Le sequenze duplicate e i valori negativi sono segnalati come errori. La giacenza di ogni articolo deve rientrare in `int`; gli importi complessivi devono rientrare in `int64`.
