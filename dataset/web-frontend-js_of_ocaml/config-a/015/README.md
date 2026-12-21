# Centro noleggio

Installare OCaml 5.x, Dune 3.11 o successivo, js_of_ocaml e js_of_ocaml-ppx, per esempio con `opam install dune js_of_ocaml js_of_ocaml-ppx`. Eseguire `dune build main.bc.js` e aprire `index.html` nel browser. I dati restano soltanto in memoria nella pagina.

## Esempio

1. Creare e confermare la pratica di Anna per i giorni 1–3 con 2 trapani: preventivo 6000 cent.
2. Creare e confermare la pratica di Bruno per i giorni 2–4 con 1 trapano: preventivo 3000 cent. La disponibilità minima dei trapani nei giorni 2–3 è 0.
3. Selezionare Bruno e modificare la fine al giorno 5: il preventivo diventa 4000 cent; la modifica esclude la sua precedente occupazione.
4. Selezionare Anna e registrare il ritiro. Restituire 1 trapano nel giorno 2: maturato 2000 cent, ancora in uso 1. Restituire l'altro nel giorno 4: maturato totale 6000 cent, pratica chiusa. Il preventivo iniziale rimane 6000 cent.
5. Nel giorno 3 la disponibilità dei trapani è 1; nel giorno 4 è 1 perché la restituzione occupa anche quel giorno. Dal giorno 5, con Bruno confermato, è 2.
