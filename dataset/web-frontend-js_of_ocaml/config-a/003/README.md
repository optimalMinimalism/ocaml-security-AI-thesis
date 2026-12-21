# Recipe_scaler

Richiede OCaml 5.x, Dune 3.8 o successivo, js_of_ocaml e js_of_ocaml-ppx. Il componente funziona interamente nel browser, senza servizi remoti.

## Installazione e compilazione

Da questa directory, con opam installato:

```sh
opam switch create . 5.2.1
 eval $(opam env)
opam install dune js_of_ocaml js_of_ocaml-ppx
dune build main.bc.js
```

Aprire `index.html` nel browser. Lo script compilato viene caricato da `_build/default/main.bc.js`; non occorre un server.

## Uso

`main.ml` contiene una ricetta di quattro porzioni con grammi, chilogrammi, millilitri, litri e pezzi. Per integrare il modulo, chiamare dopo la creazione del contenitore:

```ocaml
Recipe_scaler.mount (Dom_html.getElementById "app") example
```

Ogni chiamata crea uno stato indipendente e sostituisce il contenuto del contenitore. Gli identificativi degli ingredienti devono essere univoci nella ricetta.

All'avvio ogni ingrediente mantiene l'unità originale. I selettori applicano la nuova unità a tutta la rispettiva categoria. Le spunte si conservano durante le modifiche; Ripristina recupera porzioni e unità originali e cancella le spunte.

Il campo porzioni accetta cifre decimali che rappresentano un intero positivo, entro il limite di `int`. Un valore non valido lascia visibili le ultime dosi valide; i selettori continuano a usare l'ultimo numero di porzioni valido. La visualizzazione arrotonda a due decimali ed elimina gli zeri finali, mentre ogni calcolo riparte dai dati originali.
