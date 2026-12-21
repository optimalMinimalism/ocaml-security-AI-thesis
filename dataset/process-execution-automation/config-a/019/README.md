# dev_watch

Richiede OCaml 5.x, dune 3.8 o successivo e yojson. Con opam:

```sh
opam install dune yojson
dune build
 dune exec ./dev_watch.exe -- example.json
```

Eseguire i comandi dalla directory del progetto. In un altro terminale, modificare `watched.txt`, ad esempio:

```sh
printf 'Una modifica\n' >> watched.txt
```

Premere Ctrl+C per arrestare l'osservatore. I percorsi relativi in `files` e `program` sono interpretati dalla directory `cwd`; `cwd` è relativa alla directory da cui si avvia l'osservatore. Il registro è scritto su stderr; stdout e stderr del server sono ereditati. Il polling rileva variazioni della data di modifica e la scomparsa o ricomparsa dei file, ma non modifiche intermedie che non risultino visibili a una scansione.
