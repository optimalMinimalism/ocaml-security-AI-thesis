# Mosaico

Richiede OCaml 5.x, opam e Python 3 per il solo server di esempio.

## Compilazione e avvio

Dalla radice del progetto, con uno switch OCaml 5.x attivo:

```sh
opam install . --deps-only
opam exec -- dune build app/main.bc.js
python3 -m http.server 8000
```

Aprire http://localhost:8000/index.html. Il server deve servire la radice del progetto, inclusa `_build`.

Per creare uno switch, se necessario:

```sh
opam switch create . 5.2.1
```

## Integrazione

La libreria espone:

```ocaml
open Js_of_ocaml

let avvia (contenitore : Dom_html.element Js.t) =
  Mosaico.mount contenitore [|
    "white"; "black"; "red"; "orange";
    "yellow"; "green"; "blue"; "purple"
  |]
```

Chiamare dopo la creazione del contenitore DOM. Ogni montaggio aggiunge un editor indipendente e copia la tavolozza. Fornire otto stringhe CSS valide e distinte.

## Utilizzo

1. Selezionare un colore e fare clic sulle celle con Disegna.
2. Scegliere Riempimento e fare clic sulla regione da colorare: vengono considerate soltanto le connessioni ortogonali.
3. Annulla rimuove un'intera operazione; Ripeti la ripristina. Sono conservate al massimo venti operazioni. Una nuova modifica elimina le ripetizioni; un clic senza cambiamenti non modifica la cronologia.
4. Esporta JSON scarica `mosaico.json` con `width`, `height`, `palette` e `cells`. La matrice contiene sedici righe di sedici indici, da 0 a 7.

La griglia parte interamente dal colore di indice 0. I conteggi vengono ricalcolati dopo ogni modifica, annullamento e ripetizione. I pulsanti sono utilizzabili anche con Tab e Invio/Spazio. Tutti i dati rimangono in memoria nel browser; ricaricare la pagina azzera il lavoro.
