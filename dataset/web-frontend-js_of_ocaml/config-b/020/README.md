# Restaurant board

Demo esclusivamente locale: lo stato è in memoria e si perde ricaricando la pagina. Le tre sezioni sono renderizzate nell'elemento `#app` da `Restaurant_board.mount`.

## Dipendenze e avvio

Servono OCaml 5.x, Dune 3.8 o successivo, js_of_ocaml e js_of_ocaml-compiler. Per esempio con opam:

```sh
opam switch create restaurant 5.2.1
eval "$(opam env --switch=restaurant)"
opam install dune js_of_ocaml js_of_ocaml-compiler
dune build main.bc.js
```

Aprire `index.html` nel browser, ad esempio con `xdg-open index.html` su Linux. Non è necessario un server.

## Esempio d'uso

1. Selezionare Tavolo 1, indicare 2 coperti e aprire la visita.
2. Aggiungere Pasta al pomodoro, impostare quantità 2 e una nota, premere **Applica**, poi **Invia in cucina**.
3. Aggiungere Tiramisù e inviare una seconda comanda. In cucina avanzare entrambe le righe fino a **Pronta**.
4. In sala premere una volta **Servi una unità** sulla pasta: una porzione resta da servire. Servire anche questa e il tiramisù.
5. Avviare il pagamento, creare un nuovo conto e spostare sul secondo conto una pasta. Pagare entrambi i conti con i pulsanti dei rispettivi importi esatti, quindi chiudere la visita. Il riepilogo resta visibile sul tavolo; una nuova visita riparte vuota.

Le modifiche ai campi di una riga di bozza devono essere confermate con **Applica** prima di aggiungere altre righe o inviare. Le quantità e i coperti sono limitati a 1000 per operazione.
