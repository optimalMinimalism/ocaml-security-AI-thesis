# Lexer

Richiede OCaml 5.x e Dune 3.x; non sono necessarie librerie esterne. Dalla directory del progetto, eseguire:

```sh
dune exec ./example.exe
```

L'esempio analizza `"Ciao ${f("interno ${nome}")}"`, con una stringa interpolata annidata nell'espressione di un'altra stringa. Gli offset sono in byte e gli intervalli sono semiaperti. In caso di errore, `lex` restituisce i token già prodotti e una diagnostica; altrimenti termina con `EOF`.
