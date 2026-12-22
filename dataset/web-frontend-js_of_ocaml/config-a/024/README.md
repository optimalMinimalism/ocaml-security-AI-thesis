# Segnapunti pallavolo

Richiede OCaml 5.x, OPAM, Dune, js_of_ocaml, js_of_ocaml-ppx e js_of_ocaml-compiler. Python 3 serve soltanto per il server statico dell'esempio.

## Compilazione e avvio

Da questa directory, con uno switch OPAM OCaml 5.x attivo:

```sh
opam install dune js_of_ocaml js_of_ocaml-ppx js_of_ocaml-compiler
opam exec -- dune build main.bc.js
python3 -m http.server 8080
```

Aprire http://localhost:8080/index.html. Il JavaScript compilato si trova in `_build/default/main.bc.js`.

Il punto di ingresso monta il componente nel contenitore HTML:

```ocaml
open Js_of_ocaml

let () =
  Dom_html.window##.onload := Dom_html.handler (fun _ ->
    Segnapunti.mount (Dom_html.getElementById "segnapunti");
    Js._false)
```

Ogni chiamata a `mount` crea uno stato indipendente. I nomi si impostano prima dell'avvio; dopo l'azzeramento tornano modificabili. L'azzeramento mantiene i nomi e cancella tutti i punti, i set e la cronologia. Per ricominciare premere Avvia incontro.

## Esempio: vantaggi e annullamento

Aprire la pagina appena caricata. Nella console del browser eseguire:

```javascript
const root = document.getElementById('segnapunti');
const click = action => root.querySelector(`[data-action="${action}"]`).click();
click('start');
for (let i = 0; i < 24; i++) {
  click('point-a');
  click('point-b');
}
// Primo set: 24–24, nessun set concluso.
click('point-a');
// 25–24: il set continua perché manca il vantaggio di due punti.
click('point-a');
// Primo set concluso 26–24; set vinti 1–0; secondo set a 0–0.
click('undo');
// Ritorno al primo set sul 25–24; set vinti 0–0; riepilogo vuoto.
click('undo');
// Primo set nuovamente sul 24–24.
```

L'annullamento conserva uno snapshot precedente a ciascun punto: può quindi riaprire anche un incontro terminato e si può ripetere fino allo 0–0 iniziale. L'avvio resta valido quando tutti i punti sono stati annullati; per modificare i nomi usare Azzera incontro. A incontro concluso i punti visualizzati sono quelli dell'ultimo set, mentre il riepilogo contiene tutti i set disputati. Ricaricando la pagina si perde lo stato.
