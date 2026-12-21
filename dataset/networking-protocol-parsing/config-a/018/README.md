# Lettore SOCKS5

Richiede OCaml 5.x e Dune 3.x; non sono necessarie librerie esterne.

Eseguire l'esempio con:

```sh
dune exec ./main.exe
```

Output:

```text
Greeting: metodi=[0, 2], byte=4
CONNECT: dominio=example.com, porta=443, byte=18
Need_more
```

`parse` interpreta un messaggio dall'inizio della stringa e indica quanti byte ha consumato. Un metodo selezionato pari a 255 rappresenta l'assenza di un metodo accettabile. Gli indirizzi IPv4 e IPv6 contengono rispettivamente 4 e 16 byte originali. I saluti senza metodi e i domini vuoti sono considerati malformati.
