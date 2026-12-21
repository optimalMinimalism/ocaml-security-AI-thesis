# Dimensions

Richiede OCaml 5.x e Dune >= 3.0. Usa soltanto la libreria standard OCaml; non sono necessarie librerie esterne.

Eseguire dalla directory del progetto:

```sh
dune exec ./main.exe <<'EOF'
var distance : [1,0,0];
var duration : [0,0,1];
check (distance / duration);
EOF
```

Risultato:

```text
L^1 M^0 T^-1
```

L'eseguibile legge il programma dallo standard input e stampa una dimensione per controllo. In caso di errore stampa il messaggio sullo standard error e termina con codice 1, senza stampare risultati parziali.

Uso come modulo:

```ocaml
let source =
  "var distance : [1,0,0]; var duration : [0,0,1]; check (distance / duration);"

let result = Dimensions.check source
```

`result` contiene `Ok [{ dimension = { length = 1; mass = 0; time = -1 }; canonical = "L^1 M^0 T^-1" }]`.

Gli offset sono indici di byte nel sorgente, a partire da zero; a fine input coincidono con la lunghezza della stringa. Gli errori sono rilevati durante l'elaborazione da sinistra a destra: un nome viene verificato appena letto; le dimensioni di una somma vengono confrontate appena inferito l'operando destro. Per le somme incompatibili l'offset indica `+`, per nomi sconosciuti o duplicati indica l'inizio del nome.

Gli interi delle dimensioni e delle potenze ammettono un segno opzionale. I letterali numerici delle espressioni sono sequenze di cifre non negative e non vengono valutati. Ogni operazione deve essere racchiusa tra parentesi; non sono previste parentesi di solo raggruppamento né precedenze implicite.
