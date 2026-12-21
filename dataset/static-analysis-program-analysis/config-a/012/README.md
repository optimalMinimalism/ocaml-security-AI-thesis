# Stack check

Richiede OCaml 5.x e Dune 3.x. Non sono necessarie librerie esterne: il modulo usa soltanto la libreria standard di OCaml.

Eseguire l'esempio con:

```sh
dune exec ./example.exe
```

La raggiungibilità strutturale è indipendente dalla propagazione delle altezze. I contributi già propagati restano registrati anche se in seguito la loro sorgente diventa un conflitto; un conflitto non propaga nuove altezze. Le diagnostiche di prosecuzione oltre il programma riguardano tutte le istruzioni strutturalmente raggiungibili, anche quando la propagazione delle altezze si è arrestata prima di raggiungerle.
