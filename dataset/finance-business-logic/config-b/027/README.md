# Rimborsi

Requisiti: OCaml 5.x e Dune >= 3.0. Nessuna libreria esterna: il modulo usa soltanto la libreria standard. Dune è lo strumento di compilazione.

## Esecuzione

```sh
dune build
dune exec ./main.exe
```

Output:

```text
Anna 2026-12: km=350 franchigia=100 teorico=6000 riconosciuto=4000 centesimi
  T001: franchigia=100 primo=50 secondo=0 teorico=1500 riconosciuto=1500 escluso=0
  T002: franchigia=0 primo=50 secondo=150 teorico=4500 riconosciuto=2500 escluso=2000
```

T001 attraversa la franchigia; T002 esaurisce il primo scaglione e raggiunge il massimale. Il teorico continua a essere calcolato anche dopo l'esaurimento del massimale.

L'API è `Rimborsi.calcola : politica -> trasferta list -> rendiconto list`. Ogni coppia dipendente-mese ha contatori indipendenti. Ordinamento lessicografico per dipendente e mese, poi per data e identificativo nei dettagli. Non vengono creati rendiconti per coppie prive di trasferte; le trasferte a zero chilometri sono mantenute.

Valori negativi, date non valide, identificativi duplicati e overflow generano `Invalid_argument`. I chilometri e gli importi sono sempre `int64`; non vengono usati calcoli in virgola mobile. Gli anni ammessi sono 0001–9999 e il calendario è gregoriano. Gli identificativi sono univoci nell'intero input.
