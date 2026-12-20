# Fatturazione piani

Dipendenze: OCaml 5.x e Dune >= 3.0. Nessuna libreria esterna: il modulo usa soltanto Stdlib.

Esecuzione:

```sh
dune build
dune exec ./main.exe
```

L'esempio usa un periodo di 30 giorni e uno sconto del 10%: piano base nei giorni 1–10, premium nei giorni 11–20, sospensione nei giorni 21–30. La variazione ridondante al giorno 5 non divide la prima riga.

Output atteso, con tutti gli importi in centesimi:

```text
Fattura cliente-1 (centesimi)
base: giorni 1-10 (10), imponibile=900 IVA=180 totale=1080
premium: giorni 11-20 (10), imponibile=1800 IVA=360 totale=2160
Totali: imponibile=2700 IVA=540 da pagare=3240
```

Un abbonamento sospeso per tutto il periodo produce comunque una fattura, con lista di righe vuota e tutti i totali a zero. Un piano gratuito o uno sconto del 100% mantiene invece le righe dei periodi attivi, con importi zero.
