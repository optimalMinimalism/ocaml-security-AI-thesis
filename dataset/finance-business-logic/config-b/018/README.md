# Preventivi

Richiede OCaml 5.x e Dune 3.x; non sono necessarie librerie esterne. Eseguire `dune exec ./main.exe`.

L'esempio usa aliquote del 10% e del 22%. I due netti sono uguali: il centesimo di consegna residuo va alla riga A, il cui identificativo precede B. Il totale generale è 233 centesimi.

Gli importi e i prodotti intermedi sono verificati rispetto al limite di `int64`; in caso di superamento, `calcola` restituisce `Overflow`.
