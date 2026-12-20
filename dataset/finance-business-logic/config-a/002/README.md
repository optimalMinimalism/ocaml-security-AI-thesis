# Provvigioni

Requisiti: OCaml 5.x e Dune >= 3.0. Il codice usa esclusivamente Stdlib; non servono librerie esterne.

Esecuzione dell'esempio:

```sh
dune build
dune exec ./main.exe
```

Tutti gli importi stampati sono in centesimi. Gli scaglioni dell'esempio applicano il 5% ai primi 100000 centesimi e il 10% alla parte successiva.

Output atteso:

```text
anna: fatturato_netto=180000
  scaglione 1: base=100000 provvigione=5000
  scaglione 2: base=80000 provvigione=8000
  premio=5000 riduzione_tetto=2000 finale=16000
bruno: fatturato_netto=0
  scaglione 1: base=0 provvigione=0
  scaglione 2: base=0 provvigione=0
  premio=1000 riduzione_tetto=0 finale=1000
```

Anna ha una vendita di 200000 e un reso di 20000: la provvigione degli scaglioni e' 13000. Raggiunge la soglia premio di 150000 e matura altri 5000. Il totale di 18000 viene limitato dal tetto di 16000.

Bruno non ha movimenti, ma compare nel prospetto e raggiunge la propria soglia premio pari a zero.

Il saldo viene limitato a zero solo dopo aver sommato tutti i movimenti del mese. Ogni contributo viene arrotondato separatamente al centesimo, con meta' verso l'alto, prima della somma e dell'aggiunta del premio. Il tetto si applica al totale risultante.
