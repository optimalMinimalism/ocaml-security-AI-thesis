# Annunciator

Requisiti: OCaml 5.x e Dune >= 3.0. Il modulo usa esclusivamente la libreria standard OCaml; non sono necessarie librerie esterne. Dune è lo strumento di compilazione.

Esecuzione dell'esempio:

```sh
dune build
dune exec ./example.exe
```

L'API è immutabile: `create` costruisce lo stato, `handle stato evento` restituisce `(nuovo_stato, fotografia)` e `snapshot stato` consulta lo stato senza modificarlo. Per gli eventi successivi bisogna utilizzare il nuovo stato restituito.

Il contatore è globale allo stato, parte da `1L` e aumenta soltanto quando nasce una nuova attivazione. Una ricomparsa sostituisce l'attivazione ancora conservata dello stesso identificativo e ne azzera il riconoscimento. Un riconoscimento deve indicare esattamente il numero corrente.

Le fotografie contengono anche le segnalazioni assenti ancora da riconoscere. `attention` vale `true` soltanto se esiste una condizione presente non riconosciuta. Le priorità possono essere qualsiasi valore `int`.

Gli identificativi duplicati nella configurazione causano `Invalid_argument`. Dopo aver assegnato `Int64.max_int`, un'ulteriore nuova attivazione causa `Activation_counter_exhausted`, senza modificare lo stato passato. Gli altri eventi restano gestibili.
