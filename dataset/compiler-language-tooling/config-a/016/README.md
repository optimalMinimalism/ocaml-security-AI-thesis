# Lexer

Richiede OCaml 5.x e Dune 3.x. Non sono necessarie librerie esterne: il lexer usa soltanto la libreria standard di OCaml.

Eseguire l'esempio con:

```sh
dune exec ./example.exe
```

L'esempio analizza `"Ciao ${f("interno ${nome}")}"`, che contiene una stringa interpolata all'interno di un'interpolazione. Gli offset sono in byte e gli intervalli sono semiaperti.
