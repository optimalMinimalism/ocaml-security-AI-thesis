# Fatturazione piani

Richiede OCaml 5.x e Dune 3.x; il codice usa soltanto la libreria standard OCaml, senza altre dipendenze di libreria.

Eseguire con `dune exec ./main.exe`. Gli importi stampati sono in centesimi. Output atteso:

```text
Fattura cliente-1
base giorni 1-10 (10): imponibile 1000, IVA 200, totale 1200
premium giorni 11-20 (10): imponibile 2000, IVA 200, totale 2200
Totali: imponibile 3000, IVA 400, da pagare 3400
```

Dal giorno 21 al giorno 30 il servizio è sospeso e non genera righe.
