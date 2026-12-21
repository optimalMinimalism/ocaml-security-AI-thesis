# Rewrite

Dipendenze: OCaml 5.x e Dune 3.x. Il codice usa solo la libreria standard OCaml.

Esecuzione dell'esempio:

```sh
dune exec ./main.exe -- 10 < example.trs
```

Output:

```text
Initial: add(zero,succ(zero))
Rule 0 at []: succ(zero)
Final: succ(zero)
Normal_form
```

Il numero passato al programma è il limite massimo di passi. Gli errori sono rappresentati dal tipo `Rewrite.error`; gli offset si riferiscono ai byte della stringa di input.
