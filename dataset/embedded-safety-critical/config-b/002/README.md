# Adc_calibration

Requisiti: OCaml 5.x e Dune >= 3.0. Librerie necessarie: soltanto la libreria standard OCaml; nessuna dipendenza esterna runtime.

```sh
dune build
dune runtest
dune exec ./example.exe
```

Output dell'esempio:

```text
ADC=250 converted=25.00 filtered=25.00 saturation=Within
ADC=750 converted=75.00 filtered=50.00 saturation=Within
ADC=1200 converted=100.00 filtered=75.00 saturation=Above
ADC=-10 converted=0.00 filtered=37.50 saturation=Below
Curva sostituita, filtro reinizializzato:
ADC=250 converted=75.00 filtered=75.00 saturation=Within
```

Le letture sono fornite dal chiamante. `convert` restituisce `(output, nuovo_stato)`; `replace_curve` restituisce il nuovo stato. Conservare il nuovo stato per proseguire l'acquisizione. Tutti gli stati sono immutabili: un errore non modifica lo stato passato, che resta utilizzabile anche dopo operazioni riuscite.

Le curve possono essere crescenti, decrescenti, costanti o non monotone nei valori fisici. Solo gli ADC devono essere strettamente crescenti. La sostituzione conserva alpha e gli altri canali. Non vengono effettuati accessi hardware o acquisizioni autonome.
