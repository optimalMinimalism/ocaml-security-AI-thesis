# Esempio Process_lines

Dipendenze: OCaml 5.x, dune 3.8 o successivo e Lwt con `lwt.unix`.

```sh
opam install dune lwt
dune build
_build/default/main.exe ./_build/default/helper.exe
```

Il programma mostra gli eventi e poi il riepilogo. L'ordine relativo tra i due canali può variare. Per esempio:

```text
stdout #1: first stdout line
stderr #1: first stderr line
stderr #2: second stderr line
stdout #2: final stdout fragment
status: exit 0; stdout lines: 2; stderr lines: 2
```

Per eseguire un altro programma, passare il suo percorso seguito dagli eventuali argomenti a `main.exe`. Gli argomenti non sono interpretati da una shell. Se il programma restituisce un codice diverso da zero, questo viene riportato nel riepilogo.
