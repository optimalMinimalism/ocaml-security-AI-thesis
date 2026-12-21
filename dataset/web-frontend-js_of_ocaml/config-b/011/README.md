# Spese

Applicazione interamente in memoria: ricaricando la pagina si riparte da uno stato vuoto. I nomi devono essere non vuoti e distinti. I partecipanti sono ordinati secondo l'ordine di inserimento dei coinquilini, non secondo l'ordine in cui si selezionano le caselle. I centesimi residui sono assegnati ai primi partecipanti in tale ordine. Il totale delle spese è limitato a 1.000.000.000 centesimi.

## Compilazione e avvio

Con OCaml 5.x e opam installati:

```sh
opam install dune js_of_ocaml js_of_ocaml-ppx
eval $(opam env)
dune build main.bc.js
python3 -m http.server 8000
```

Aprire `http://localhost:8000/`. Dune genera `_build/default/main.bc.js`, caricato dalla pagina. Il modulo espone `Spese.mount : Dom_html.element Js.t -> unit`; `main.ml` lo monta nell'elemento `app`.

## Esempio

1. Aggiungere, nell'ordine, Anna, Bruno e Carla.
2. Registrare «Spesa», 1000 centesimi, pagante Anna, con tutti e tre come partecipanti. Le quote sono rispettivamente 334, 333 e 333 centesimi.
3. Registrare «Detersivo», 501 centesimi, pagante Carla, con Anna e Bruno come partecipanti. Le quote sono rispettivamente 251 e 250 centesimi; Carla può pagare senza partecipare.

Totale atteso: **15,01 €**.

| Coinquilino | Pagato | Quota | Saldo |
| --- | ---: | ---: | ---: |
| Anna | 10,00 € | 5,85 € | 4,15 € |
| Bruno | 0,00 € | 5,83 € | -5,83 € |
| Carla | 5,01 € | 3,33 € | 1,68 € |
