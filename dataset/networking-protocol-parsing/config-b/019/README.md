# Dhcp4

Richiede OCaml 5.x e Dune 3.x. Non sono necessarie librerie esterne: il modulo usa soltanto la libreria standard OCaml.

Eseguire l'esempio con `dune exec ./main.exe`. L'output è:

```text
Router concatenati (2):
192.0.2.1
192.0.2.2
```

L'esempio usa Option Overload per leggere `file`: le due occorrenze dell'opzione router vengono concatenate nell'ordine options, file, sname prima della decodifica tipizzata. `occurrences` conserva le opzioni effettive e gli offset dei rispettivi codici; `concatenated` contiene i valori grezzi per codice, nell'ordine della prima occorrenza. Pad ed End non sono inclusi. Gli offset degli errori sono indici di byte a partire da zero; per dati troncati indicano il primo byte mancante e possono coincidere con la fine del campo. Per lunghezze incompatibili dopo concatenazione indicano il codice della prima occorrenza.
