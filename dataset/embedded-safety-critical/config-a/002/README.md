# Adc_calibration

Requisiti: OCaml 5.x e Dune >= 3.0. L'unica libreria necessaria è la libreria standard di OCaml, collegata automaticamente. Non sono necessarie dipendenze opam aggiuntive oltre a Dune per la compilazione.

Esecuzione:

```sh
dune build
dune exec ./example.exe
```

Output dell'esempio:

```text
temperature ADC=300 converted=20.00 filtered=20.00 saturation=Within
temperature ADC=500 converted=40.00 filtered=30.00 saturation=Within
temperature ADC=0 converted=0.00 filtered=15.00 saturation=Below
temperature ADC=1000 converted=80.00 filtered=47.50 saturation=Above
pressure ADC=250 converted=7.50 filtered=7.50 saturation=Within
temperature ADC=500 converted=60.00 filtered=60.00 saturation=Within
temperature ADC=900 converted=20.00 filtered=40.00 saturation=Within
Errore atteso: Canale "temperature": la curva richiede almeno due punti.
temperature ADC=500 converted=60.00 filtered=50.00 saturation=Within
```

`convert` restituisce una misura e un nuovo stato. Il chiamante passa questo stato alla lettura successiva. `replace_curve` restituisce uno stato con memoria del filtro azzerata solo per il canale interessato. Gli stati sono persistenti: anche dopo un successo o un errore, quello precedente resta utilizzabile.

Sono ammesse curve crescenti, decrescenti, costanti o non monotone nei valori fisici; solo gli ADC devono essere strettamente crescenti. Le letture esterne vengono limitate all'estremo corrispondente prima di aggiornare il filtro. I calcoli usano float OCaml e sono soggetti al normale arrotondamento in virgola mobile; la combinazione convessa del filtro implementa una forma numericamente stabile della formula richiesta.
