# Editor di sottotitoli

Richiede OCaml 5.x, opam e un browser moderno. Installare le dipendenze e compilare dalla radice del progetto:

```sh
opam install dune js_of_ocaml js_of_ocaml-compiler js_of_ocaml-lwt lwt yojson
dune build main.bc.js
python3 -m http.server 8000
```

Aprire http://localhost:8000/ e usare la tabella, il cursore e i comandi. Le modifiche ai campi vengono accettate quando il campo perde il fuoco o si preme Invio. Il JSON scaricato è un array di oggetti con `id`, `start_ms`, `end_ms` e `text`. I tempi sono espressi in millisecondi.

L'esempio contiene tre sottotitoli e dura 15000 ms; i primi due si sovrappongono tra 3000 e 5000 ms. Il modulo espone `Subtitle_editor.mount` e il tipo `subtitle`; gli intervalli iniziali devono soddisfare `0 <= start_ms < end_ms <= duration_ms` e la durata deve essere positiva.
