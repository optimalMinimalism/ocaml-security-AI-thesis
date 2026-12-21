# Lettore SOCKS5

Richiede OCaml 5.x e Dune 3.x. Librerie necessarie: soltanto la libreria standard OCaml; nessuna libreria esterna.

Eseguire l'esempio con `dune exec ./main.exe`. Output:

```text
Greeting: methods=[0, 2], consumed=4
Need_more
CONNECT: domain=example.com, port=80, consumed=18
```

`Socks5.parse` interpreta un messaggio all'inizio del buffer e non consuma eventuali byte successivi. Gli indirizzi IPv4 e IPv6 sono stringhe contenenti rispettivamente 4 e 16 byte originali; i domini sono stringhe di byte. Un saluto con zero metodi è considerato malformato. I nomi di dominio di lunghezza zero sono mantenuti come stringhe vuote; non viene effettuata validazione DNS. Le porte sono interi in ordine host ottenuti dai due byte in ordine di rete.
