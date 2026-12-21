# Noleggi

Richiede OCaml 5.x, Dune 3.8 o successivo, js_of_ocaml 5.x e js_of_ocaml-ppx 5.x. Per esempio, con opam:

```sh
opam install dune js_of_ocaml js_of_ocaml-ppx
dune build main.bc.js
```

Aprire `index.html` nella directory del progetto, oppure servirla con un server HTTP statico. I dati sono temporanei e scompaiono ricaricando la pagina. La funzione pubblica `Noleggi.mount` accetta un elemento DOM e il catalogo; `main.ml` mostra l'integrazione.

## Esempio manuale

1. Creare la pratica A per il cliente Ada, giorni 1–3, con 3 trapani, e confermarla. Preventivo: 9000 centesimi.
2. Creare la pratica B per Bruno, giorni 2–4, con 2 trapani, e confermarla. Preventivo: 6000 centesimi. Per i giorni 2–3 la disponibilità minima dei trapani è 0.
3. Selezionare B, cambiare la quantità a 1 e applicare la modifica. Il suo preventivo diventa 3000 centesimi e la disponibilità minima nei giorni 2–3 diventa 1.
4. Selezionare A e registrare il ritiro. Registrare un primo rientro di 1 trapano il giorno 2: maturato 2000 centesimi, 2 ancora in uso. Registrare un secondo rientro di 2 trapani il giorno 4: maturato complessivo 10000 centesimi, preventivo iniziale 9000 centesimi, pratica chiusa. La disponibilità dei trapani il giorno 3 è 2; il giorno 4 è 2; il giorno 5 è 5.

Le restituzioni occupano anche il proprio giorno. Un'unità non ancora restituita rimane occupata senza termine; una disponibilità negativa evidenzia sovrapposizioni con prenotazioni conservate. Il ritiro controlla anche le unità fisicamente fuori nel giorno prenotato. Le modifiche inserite nell'editor di una prenotazione sono applicate solo con l'apposito comando; il ritiro usa i dati già confermati.
