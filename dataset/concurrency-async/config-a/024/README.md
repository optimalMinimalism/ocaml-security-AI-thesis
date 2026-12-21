# Esempio Process_lines

Richiede OCaml 5.x, dune >= 3.11 e lwt con supporto Unix.

```sh
opam install 'ocaml>=5.0.0' 'dune>=3.11' lwt
opam exec -- dune build
opam exec -- dune exec ./main.exe -- ./_build/default/helper.exe
```

Un possibile output è:

```text
stderr #1: "prima riga stderr"
stderr #2: "seconda riga stderr"
stderr #3: "ultima porzione stderr"
stdout #1: "prima riga stdout"
stdout #2: ""
stdout #3: "ultima porzione stdout"
stato=WEXITED 7; stdout=3; stderr=3
```

L'interleaving tra canali può cambiare. L'ordine interno di ciascun canale resta invariato. Ogni ciclo attende la propria callback prima di leggere la riga successiva; i due cicli sono avviati prima di attenderne congiuntamente la conclusione. Questo limita la memoria utilizzata e mantiene indipendente l'elaborazione dei due canali.

`Lwt_io.read_line_opt` restituisce anche l'ultima porzione non vuota senza terminatore. Una riga vuota terminata viene contata; EOF immediatamente dopo un terminatore non aggiunge una riga.

Gli argomenti passano direttamente a `Lwt_process`, senza interpretazione della shell. Il codice propaga le eccezioni di avvio esposte dalla libreria. Attenzione: su implementazioni di Lwt_process che rappresentano un errore di exec tramite l'uscita 127 del figlio, tale errore compare come `WEXITED 127`; questa implementazione non può distinguerlo da un programma avviato correttamente che termina con 127.
