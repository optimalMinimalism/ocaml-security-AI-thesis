# Contact panel

Dipendenze: OCaml 5.x e Dune 3.x. Il codice usa soltanto la libreria standard OCaml.

Compilare ed eseguire:

```sh
dune build
dune exec ./demo.exe
```

L'esempio annulla un rimbalzo e conferma un cambiamento tramite `Advance`. Output atteso:

```text
Confermato pulsante=true a 30 ms
Fotografia pulsante: confermato=true, pendente=false
```

Se una scadenza supera `Int64.max_int`, la fotografia la rappresenta con `deadline_ms = None`: nessun istante rappresentabile può raggiungerla. Un campione può comunque annullare il cambiamento pendente.
