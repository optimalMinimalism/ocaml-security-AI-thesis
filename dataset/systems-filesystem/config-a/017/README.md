# Line_endings

Dipendenze: OCaml 5.x, Dune 3.x, libreria standard OCaml e libreria Unix distribuita con OCaml. Non sono necessarie librerie esterne.

Eseguire `dune exec ./example.exe` per creare un file con terminazioni CRLF, CR e LF e convertirlo in `example_output/mixed.txt`. L'esempio stampa 2 terminazioni cambiate e conserva l'assenza di terminazione sull'ultima riga.

I percorsi devono essere relativi e non possono contenere componenti vuoti, `.` o `..`. Le directory sorgente e destinazione devono essere distinte e non annidate. In caso di errore durante la scrittura, il file di destinazione può rimanere parziale.
