# Contabilità commesse

Richiede OCaml 5.x e Dune 3.x; non usa librerie oltre alla libreria standard di OCaml. Compilazione ed esecuzione:

```sh
dune build
dune exec ./esempio.exe
```

Gli importi stampati sono in centesimi; le coppie indicano periodo/cumulato. Nel secondo periodo la revisione di A porta il ricavo cumulato obiettivo da 50000 a 30000, generando una rettifica di -20000. La fattura di B nel primo periodo è anticipata. A è completata nel terzo periodo, dopo la sua fattura finale. Il primo riepilogo viene consultato nuovamente alla fine.

`inizializza` segnala input iniziali non validi con `Invalid_argument`; i comandi restituiscono errori funzionali senza modificare lo stato. I calcoli verificano gli overflow int64 e restituiscono `Overflow`; il prodotto dell'avanzamento deve rientrare in int64. Per una commessa completata l'avanzamento esposto è convenzionalmente 100%. I riepiloghi e gli stati sono immutabili; conservare lo stato restituito da ogni comando riuscito.
