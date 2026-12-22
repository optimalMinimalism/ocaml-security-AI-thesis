# Lexer di espressioni

Requisiti: OCaml 5.x e Dune >= 3.0. Il codice usa soltanto la libreria standard di OCaml; non servono librerie esterne o generatori lessicali.

Eseguire l'esempio dalla directory del progetto:

```sh
dune exec ./example.exe
```

L'esempio analizza questo sorgente, con una seconda stringa interpolata dentro la prima interpolazione:

```text
"Ciao ${user + "interno ${1 + 2}"}!"
```

Uso del modulo:

```ocaml
let tokens, diagnostic = Lexer.lex source
```

Gli offset sono in byte, a partire da zero, con estremo finale escluso. Gli interi conservano le cifre originali. TEXT contiene il testo decodificato e copre nel sorgente anche i byte degli escape. Non vengono emessi TEXT vuoti.

Nel testo delle stringhe sono ammessi byte ordinari, inclusi UTF-8 e ritorni a capo. Gli escape ammessi sono \", \\, \n, \t e \$. Fuori dalle stringhe valgono esclusivamente identificatori ASCII, cifre, simboli e spaziature descritti. Le parentesi graffe ordinarie vengono emesse senza validazione sintattica; nelle interpolazioni determinano quale graffa emette INTERP_END.

Al primo errore vengono restituiti i token già riconosciuti, incluso l'eventuale prefisso testuale valido, senza EOF. Gli escape sconosciuti indicano la barra inversa; le stringhe incomplete indicano il doppio apice iniziale e le interpolazioni incomplete indicano il dollaro iniziale. Per strutture incomplete annidate viene segnalata quella più interna ancora attiva.
