# First_offer

Richiede OCaml 5.x, dune 3.x e Lwt con il pacchetto `lwt.unix`.

Installazione delle dipendenze con opam:

```sh
opam install dune lwt
```

Esecuzione dell'esempio:

```sh
dune exec ./main.exe
```

Le callback devono restituire rapidamente una promessa Lwt: il lavoro sincrono che blocca il ciclo eventi impedisce anche l'avanzamento del timer. Le risposte osservate nello stesso turno di decisione vengono confrontate nell'ordine di input; se nello stesso turno sono osservati un successo e la scadenza, prevale il successo, mentre la scadenza prevale sugli errori.
