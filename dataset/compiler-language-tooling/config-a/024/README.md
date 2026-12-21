# Esempio

Requisiti: OCaml 5.x e Dune >= 3.0. Il modulo usa soltanto la libreria standard; non servono dipendenze OCaml esterne.

Eseguire dalla directory del progetto:

```sh
dune exec ./main.exe
```

Utilizzo dell'API:

```ocaml
let result = Infix_parser.parse operators "1+2+3"
```

L'esempio stampa:

```text
Input: "1+2+3"
Binary("+", Binary("+", Integer("1")@[0,1), Integer("2")@[2,3))@[0,3), Integer("3")@[4,5))@[0,5)

Input: "2^3^4"
Binary("^", Integer("2")@[0,1), Binary("^", Integer("3")@[2,3), Integer("4")@[4,5))@[2,5))@[0,5)

Input: "(a<b)<c"
Binary("<", Binary("<", Identifier("a")@[1,2), Identifier("b")@[3,4))@[0,5), Identifier("c")@[6,7))@[0,7)

Input: "a<b<c"
Errore Sintassi [3,4): Catena non associativa alla precedenza 5: usare parentesi
```

Gli intervalli misurano byte nel testo originale. Gli errori di configurazione non hanno intervallo. Il lexer verifica l'intero input prima dell'analisi sintattica: un errore lessicale viene quindi segnalato prima di eventuali errori sintattici.
