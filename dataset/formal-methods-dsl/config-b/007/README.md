# Dimensions

Richiede OCaml 5.x e Dune 3.x. Non sono necessarie librerie oltre alla libreria standard di OCaml.

Esempio:

```sh
printf '%s\n' 'var distance : [1,0,0]; var duration : [0,0,1]; check (distance / duration);' | dune exec ./main.exe
```

Output:

```text
L^1 M^0 T^-1
```

L'eseguibile legge il programma dallo standard input. Gli errori sono stampati sullo standard error con offset a partire da zero e causano un codice di uscita diverso da zero. L'interfaccia `Dimensions.check` restituisce tutte le dimensioni e le relative forme canoniche oppure un errore, senza risultati parziali.
