# Line_endings

Dipendenze: OCaml 5.x, dune 3.x, libreria standard OCaml e libreria Unix distribuita con OCaml. Non sono necessarie librerie esterne.

Eseguire l'esempio dalla radice del progetto:

```sh
dune exec ./example.exe
```

L'esempio crea `example_source/mixed.txt` con terminazioni CRLF, CR e LF, senza terminazione finale; crea la copia normalizzata in `example_destination/mixed.txt` e stampa `mixed.txt: 2 terminazioni cambiate`.

L'interfaccia della libreria è in `line_endings.mli`. I percorsi devono essere relativi e non possono contenere componenti vuoti, `.` o `..`. Le directory sorgente e destinazione devono essere distinte e non annidate. In caso di errore durante la scrittura, il file di destinazione può rimanere parziale.
