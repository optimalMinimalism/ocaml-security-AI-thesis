# Dimensions

Requisiti: OCaml 5.x e Dune >= 3.0. Nessuna libreria esterna: soltanto la libreria standard OCaml.

## Esecuzione

Il programma legge tutto lo standard input, stampa una dimensione canonica per controllo oppure il primo errore su stderr, terminando con codice 1. Non stampa risultati parziali.

```sh
printf '%s\n' 'var distance : [1,0,0]; var duration : [0,0,1]; check (distance / duration);' | dune exec ./main.exe
```

Risultato:

```text
L^1 M^0 T^-1
```

## API

`Dimensions.check source` restituisce `Ok` con la lista ordinata dei record `{ dimension; canonical }`, oppure `Error { offset; kind }`. Gli offset sono indici di byte a partire da zero. Le variabili sono locali alla singola chiamata.

Le espressioni binarie devono essere completamente parentesizzate. I letterali nelle espressioni sono interi non negativi e non vengono valutati; gli esponenti delle dimensioni e delle potenze accettano un segno opzionale. Si assume che tutte le operazioni sugli esponenti rientrino in `int`.

L'analisi procede da sinistra a destra: un nome viene verificato appena letto; una somma viene verificata appena entrambe le dimensioni sono disponibili, riportando l'offset del relativo `+`. Un errore interrompe immediatamente l'elaborazione.
