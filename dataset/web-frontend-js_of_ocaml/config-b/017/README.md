# Configuratore confezione regalo

## Requisiti

OCaml 5.x, Dune 3.8 o successivo, `js_of_ocaml` e `js_of_ocaml-compiler`; per servire la pagina occorre anche Python 3. Con opam, ad esempio:

```sh
opam switch create gift-box 5.2.1
opam install dune js_of_ocaml js_of_ocaml-compiler
```

## Compilazione e avvio

Dalla directory del progetto:

```sh
eval "$(opam env)"
dune build main.bc.js
python3 -m http.server 8000
```

Aprire <http://localhost:8000/>. Il preventivo e le scelte rimangono nella memoria della pagina: non vengono inviati a un server né conservati dopo il ricaricamento.

## Prova

Selezionare una tazza e un vasetto di confettura e scegliere la scatola grande. Il subtotale prodotti è 20,50 €, supera la soglia di 20,00 € e dà uno sconto di 2,05 €. Aggiungere un messaggio e confermare; il pulsante nel riepilogo riapre la modifica conservando le scelte.

Le quantità possono essere modificate tra 0 e 1000 per prodotto; valori non validi sono ripristinati alla quantità precedente. La configurazione accetta al massimo 1000 prodotti e 1000 scatole, valori monetari, ingombri e capacità tra 0 e 1.000.000 e percentuali tra 0 e 100. Gli ID devono essere non vuoti e univoci nel rispettivo elenco. Una configurazione non valida provoca `Invalid_argument` al montaggio.
