# Allocazione incassi

Richiede OCaml 5.x e Dune >= 3.0. Il codice usa soltanto Stdlib; non servono librerie OCaml esterne. Dune è lo strumento di compilazione.

Compilazione ed esecuzione, dalla directory del progetto:

```sh
dune build
dune exec ./main.exe
```

L'esempio contiene due fatture di Alfa, rispettivamente da 1000 e 1500 centesimi, un credito iniziale di 200 centesimi e un incasso di 2600 centesimi. Il credito copre parte della prima fattura; l'incasso estingue entrambe e lascia 300 centesimi di credito disponibile.

Risultato atteso:

```text
Assegnazione: credito iniziale | Alfa | F001 | 200 centesimi
Assegnazione: incasso I001 | Alfa | F001 | 800 centesimi
Assegnazione: incasso I001 | Alfa | F002 | 1500 centesimi
Fattura: F001 | residuo 0 centesimi
Fattura: F002 | residuo 0 centesimi
Credito finale: Alfa | 300 centesimi
Totale applicato: Alfa | 2500 centesimi
```

Gli importi sono int64 in centesimi. I totali applicati comprendono sia il credito iniziale consumato sia gli incassi applicati. Gli identificativi sono confrontati lessicograficamente. Le assegnazioni mantengono l'ordine di produzione; le fatture finali sono ordinate per identificativo e i riepiloghi per cliente.

Tutti i crediti iniziali sono applicati prima degli incassi. Poiché l'insieme delle fatture resta fisso, un avanzo di credito implica che il cliente non abbia più fatture aperte: gli incassi successivi aumentano quindi il suo credito. Anche i clienti senza fatture compaiono nei riepiloghi.
