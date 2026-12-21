# Guida museale

## Dipendenze e compilazione

Servono OCaml 5.x, Dune 3.8 o successivo, js_of_ocaml e js_of_ocaml-ppx. Per esempio, con opam:

```sh
opam switch create museum-guide 5.2.1
opam install dune js_of_ocaml js_of_ocaml-ppx
opam exec -- dune build main.bc.js
```

Aprire `index.html` nella directory del progetto con un browser moderno. Non sono necessari framework JavaScript o servizi remoti. Lo stato vive in memoria e viene perso ricaricando la pagina.

## Esempio

Aggiungere Antichità, Gli affreschi e Strumenti antichi, in quest'ordine. Dall'ingresso alle 09:00 l'arrivo ad Antichità è alle 09:05; la sessione Gli affreschi comporta 20 minuti di attesa e Strumenti antichi 25 minuti di attesa. I pulsanti Su e Giù consentono di osservare il ricalcolo e le eventuali incompatibilità. Avviare la visita e completare Antichità alle 09:50: gli orari delle tappe restanti vengono ricalcolati. Un completamento ancora più tardivo può rendere incompatibile una sessione, che rimane comunque completabile o saltabile.

Gli orari sono minuti della stessa giornata. Le durate e i trasferimenti possono propagare orari oltre mezzanotte, visualizzati con ore superiori a 23; tali tappe risultano incompatibili con l'uscita. Il completamento non può retrocedere rispetto all'ultimo avanzamento, oltre a dover rispettare l'inizio calcolato. Un salto non sposta il visitatore. Dopo un avanzamento il ritorno alla pianificazione conserva posizione, ora e storico; l'ingresso originario non è più modificabile. L'uscita rimane modificabile in pianificazione.

`Museum_visit.mount` verifica i dati iniziali e solleva `Invalid_argument` per cataloghi o matrici non validi. Gli identificativi devono essere unici all'interno di ciascun catalogo; la posizione di ingresso deve essere distinta dagli identificativi delle sale. La matrice è direzionale e deve contenere tutte le coppie ordinate, comprese le diagonali nulle. Le chiusure possono valere 1440 per indicare la fine della giornata. Ogni istanza va montata da sola nella pagina: gli identificativi DOM dei controlli sono riservati al componente.
