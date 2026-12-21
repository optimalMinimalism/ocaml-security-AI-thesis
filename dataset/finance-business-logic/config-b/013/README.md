# Riparto dei costi

Richiede OCaml 5.x e Dune 3.x; non usa librerie oltre alla libreria standard di OCaml. Da questa directory eseguire:

```sh
dune exec ./main.exe
```

L'esempio produce:

```text
affitto:
  A: 200 centesimi
  B: 251 centesimi
  C: 250 centesimi
  non allocato: 0 centesimi
servizi:
  B: 51 centesimi
  C: 50 centesimi
  non allocato: 0 centesimi
A: totale 200, residuo 0 centesimi
B: totale 302, residuo 698 centesimi
C: totale 300, residuo 700 centesimi
```

Nel primo costo A raggiunge il massimale; i 501 centesimi rimanenti sono ridistribuiti tra B e C. Il centesimo di resto va a B per ordine lessicografico. Nel secondo costo A non ha capacità residua e il centesimo di resto va nuovamente a B. Le quote a zero sono omesse. Gli importi e i pesi devono essere tali che tutte le somme e tutti i prodotti intermedi rientrino in `int64`.
