# Riparto costi

Richiede OCaml 5.x e Dune >= 3.0. Il codice usa soltanto la libreria standard di OCaml; non sono necessarie librerie esterne.

Compilazione ed esecuzione:

```sh
dune build
dune exec ./main.exe
```

Tutti i valori monetari, compresi quelli stampati, sono centesimi.

Output dell'esempio:

```text
C1: A=2 B=5 C=4 non_allocato=0
C2: A=0 B=3 C=2 non_allocato=0
A: totale=2 residua=0
B: totale=8 residua=92
C: totale=6 residua=94
```

Per C1 le quote iniziali sono 11/3 ciascuna. A raggiunge il massimale di 2; i 9 centesimi restanti vengono ricalcolati su B e C, ottenendo 4,5 ciascuno. Dopo l'arrotondamento per difetto, il centesimo residuo va a B per ordine lessicografico.

Per C2 A ha gia esaurito la capacita. B e C ricevono quote razionali di 2,5: il centesimo residuo va nuovamente a B.

Ogni chiamata a `ripartisci` inizia con consumi nulli e mantiene lo stato soltanto durante l'elaborazione della lista ricevuta. I centri con peso zero o capacita nulla non partecipano alla distribuzione. L'importo che non puo essere assegnato rimane in `non_allocato`.

Gli input non validi sollevano `Invalid_argument`. Come precondizione, tutte le somme dei pesi e i prodotti intermedi devono rientrare in `int64`; non viene effettuato un controllo degli overflow.
