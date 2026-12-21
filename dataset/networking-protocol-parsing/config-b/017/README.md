# Syslog RFC 5424

Richiede OCaml 5.x e Dune 3.x. Il parser usa esclusivamente la libreria standard OCaml; non sono necessarie librerie esterne.

Eseguire l'esempio con `dune exec ./main.exe`. Il messaggio dimostrativo contiene due elementi SD e il valore `a\"b`, nel quale la virgoletta è rappresentata dalla sequenza RFC `\"`.

`Syslog.parse` accetta un singolo messaggio senza framing. Gli offset degli errori sono indici di byte a partire da zero; l'offset pari alla lunghezza indica la fine dell'input. I nomi e l'ordine degli elementi e dei parametri sono conservati. Il timestamp rimane testo. MSG senza BOM è trattato come sequenza arbitraria di byte; con BOM deve essere UTF-8 valido. I valori SD devono essere UTF-8 validi. Una barra inversa seguita da un carattere diverso da `"`, `\` o `]` viene conservata letteralmente, come previsto da RFC 5424.
