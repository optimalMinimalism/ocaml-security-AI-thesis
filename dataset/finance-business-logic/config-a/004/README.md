# Fatturazione abbonamenti

Richiede OCaml 5.x e Dune >= 3.0. Il codice usa soltanto Stdlib: non servono librerie esterne.

Esecuzione:

```sh
dune exec ./main.exe
```

L'esempio considera un periodo di 30 giorni e uno sconto del 10%. Il piano base costa 3000 centesimi al mese con IVA al 22%; il premium costa 6000 centesimi con IVA al 10%. Il cambio a premium decorre dal giorno 11 e la sospensione dal giorno 21.

Output atteso:

```text
Fattura cliente-1 (importi in centesimi)
base: giorni 1-10 (10), imponibile=900 IVA=198 totale=1098
premium: giorni 11-20 (10), imponibile=1800 IVA=180 totale=1980
Totali: imponibile=2700 IVA=378 da pagare=3078
```

I giorni 21-30 sono sospesi e non generano righe. La variazione del giorno 5 ripete il piano base e non interrompe la prima riga.

Il modulo costruisce intervalli consecutivi dopo aver ordinato le variazioni. Per ogni intervallo attivo calcola `prezzo_mensile * giorni * (10000 - sconto_bp) / (D * 10000)`, arrotondando una sola volta. Calcola poi e arrotonda separatamente l'IVA sull'imponibile ottenuto. Le metà sono arrotondate verso l'alto e i totali sommano le righe già arrotondate.

Gli importi e i prodotti usano int64; eventuali overflow sono segnalati con Invalid_argument. Un abbonamento sospeso per tutto il periodo riceve una fattura con lista di righe vuota e tutti i totali a zero.
