# File follower

Dipendenze: OCaml 5.x, Dune 3.8 o successivo e Lwt con `lwt.unix`. Per esempio, con opam:

```sh
opam install ocaml dune lwt
```

Compilare ed eseguire l'esempio:

```sh
dune build
dune exec ./demo.exe
```

L'esempio crea un file temporaneo, aggiunge due righe (la seconda in due scritture), arresta il monitoraggio ed elimina il file. `File_follower.start` restituisce una promessa dell'handle: gli errori di apertura iniziale vengono riportati da quella promessa; quelli successivi da `finished` e `stop`. Il callback viene atteso in sequenza. `stop` non interrompe un callback già in corso.

Il controllo di sostituzione e troncamento è periodico: modifiche transitorie non osservate durante un controllo non possono essere rilevate. Un file sostituito viene aperto nuovamente e l'eventuale frammento di riga precedente viene scartato. Se il percorso è assente, il descrittore corrente rimane aperto fino alla ricomparsa del percorso o all'arresto.
