# Spese appartamento

Richiede OCaml 5.x, Dune 3.8 o successivo, js_of_ocaml, js_of_ocaml-compiler e js_of_ocaml-ppx. Con opam:

```sh
opam install dune js_of_ocaml js_of_ocaml-compiler js_of_ocaml-ppx
dune build main.bc.js
```

Aprire `index.html` nel browser dalla directory del progetto. Il componente parte vuoto; i dati rimangono in memoria solo fino alla ricarica della pagina.

## Esempio

Inserire, nell'ordine, Anna, Bruno e Carla. Registrare:

1. «Spesa», 1000 centesimi, pagante Anna, partecipanti Anna, Bruno e Carla.
2. «Internet», 501 centesimi, pagante Bruno, partecipanti Anna e Carla.

Il totale è 15,01 €. Le quote della prima spesa sono 3,34 €, 3,33 € e 3,33 €; quelle della seconda sono 2,51 € per Anna e 2,50 € per Carla. Risultati attesi:

| Coinquilino | Pagato | Quota | Saldo |
| --- | ---: | ---: | ---: |
| Anna | 10,00 € | 5,85 € | +4,15 € |
| Bruno | 5,01 € | 3,33 € | +1,68 € |
| Carla | 0,00 € | 5,83 € | -5,83 € |

I saldi positivi sono mostrati senza il segno più. I centesimi residui seguono l'ordine di inserimento dei coinquilini selezionati.
