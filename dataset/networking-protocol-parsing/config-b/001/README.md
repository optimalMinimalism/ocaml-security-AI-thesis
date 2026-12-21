# Dns_questions

Richiede OCaml 5.x e Dune >= 3.0. Nessuna libreria OCaml esterna: viene usata soltanto la libreria standard.

```sh
dune build
dune exec ./example.exe
```

Output:

```text
example.org
Offset finale: 29
```

API principale: `Dns_questions.parse packet`. Le etichette sono stringhe binarie non normalizzate; la radice è `[]`. L'esempio stampa direttamente le etichette perché il suo nome contiene solo caratteri ASCII stampabili.

Gli errori riportano l'offset del campo incompleto, del byte con prefisso non supportato, del puntatore fuori limite oppure della posizione rivisitata in un ciclo. Per `Unexpected_end`, `needed` e `available` sono le quantità di byte richieste e disponibili a partire dall'offset indicato.

I puntatori possono riferirsi a qualsiasi posizione interna al messaggio: la destinazione viene decodificata come nome e controllata per troncamenti, prefissi non supportati e cicli. Il primo puntatore incontrato determina dove riprendere la lettura di QTYPE e QCLASS. I record dopo le domande non vengono analizzati.
