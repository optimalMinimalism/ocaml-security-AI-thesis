# Adc_calibration

Richiede OCaml 5.x e Dune 3.x. L'unica libreria necessaria e la libreria standard di OCaml; non sono richieste librerie esterne.

Compilazione ed esecuzione dell'esempio:

```sh
dune build
dune exec ./example.exe
```

L'esempio mostra interpolazione, saturazione sopra e sotto gli estremi, filtraggio e sostituzione della curva con azzeramento del filtro. Lo stato e immutabile: conservare quello restituito da ogni operazione riuscita per proseguire la sequenza; in caso di errore rimane disponibile lo stato passato all'operazione.
