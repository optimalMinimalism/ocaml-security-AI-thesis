# Process_lines

Dipendenze: OCaml 5.x, dune 3.x e Lwt con `lwt.unix`. Con opam:

```sh
opam install dune lwt
```

Compilazione ed esecuzione dalla directory del progetto:

```sh
dune build ./main.exe ./helper.exe
dune exec ./main.exe -- ./_build/default/helper.exe
```

Esempio di output (l'ordine relativo tra i canali può variare):

```text
stdout #1: first output line
stderr #1: first error line
stderr #2: second error line
stdout #2: final output without newline
status: exit 0; stdout: 2; stderr: 2
```

`args` contiene gli argomenti successivi al nome del programma; il modulo imposta `argv[0]` a `program`. Il programma viene avviato direttamente, senza shell.
