# Spese

Componente OCaml 5.x compilato in JavaScript con Dune e js_of_ocaml.

## Installazione e avvio

Con opam installato e inizializzato, dalla directory del progetto:

```sh
opam switch create . 5.2.1
eval $(opam env)
opam install . --deps-only -y
dune build main.bc.js
cp _build/default/main.bc.js public/main.js
python3 -m http.server 8000 --directory public
```

Aprire http://localhost:8000. Dopo una modifica ai sorgenti, ripetere compilazione e copia e ricaricare la pagina.

Le dipendenze sono dichiarate in `spese_app.opam`: OCaml 5.x, Dune, js_of_ocaml, js_of_ocaml-compiler e js_of_ocaml-ppx. Python serve soltanto per il server statico dell'esempio.

## Integrazione

L'interfaccia pubblica è:

```ocaml
open Js_of_ocaml

let monta (contenitore : Dom_html.element Js.t) =
  Spese.mount contenitore
```

Chiamare `mount` quando il contenitore esiste nel DOM. Ogni chiamata crea uno stato vuoto indipendente e sostituisce il contenuto del contenitore. Il punto di ingresso `main.ml` monta il componente su `#app` al caricamento della pagina.

## Esempio verificabile

La pagina parte vuota. Inserire, nell'ordine, **Anna**, **Bruno**, **Carla**. Poi registrare:

1. Descrizione `Spesa alimentare`, importo `1000`, pagante Anna, partecipanti Anna, Bruno e Carla.
2. Descrizione `Materiale comune`, importo `701`, pagante Bruno, partecipanti Anna e Carla.

Nella prima spesa le quote sono Anna 334, Bruno 333 e Carla 333 centesimi. Nella seconda sono Anna 351 e Carla 350 centesimi: Bruno paga pur non partecipando alla ripartizione.

Risultato atteso, totale **17,01 €**:

| Coinquilino | Ha pagato | Gli compete | Saldo |
| --- | ---: | ---: | ---: |
| Anna | 10,00 € | 6,85 € | +3,15 € |
| Bruno | 7,01 € | 3,33 € | +3,68 € |
| Carla | 0,00 € | 6,83 € | −6,83 € |

I saldi sommano a zero. Eliminando la seconda spesa, il totale torna a 10,00 € e i saldi diventano Anna +6,66 €, Bruno −3,33 €, Carla −3,33 €. Eliminando anche la prima, tutti i valori tornano a zero e i coinquilini possono essere rimossi.

## Regole e rappresentazione

- I nomi sono conservati come testo; vengono rimossi soltanto gli spazi iniziali e finali. Nomi vuoti o duplicati esatti non sono accettati.
- Paganti e partecipanti sono collegati mediante identificativi, non mediante i nomi.
- I partecipanti seguono sempre l'ordine di inserimento dei coinquilini, indipendentemente dall'ordine dei clic sulle caselle.
- Chi compare come pagante o partecipante in una spesa non può essere rimosso. Il vincolo viene verificato anche nel gestore dell'azione.
- Tutti i calcoli monetari usano centesimi `Int64`, mai numeri in virgola mobile. Ogni importo deve essere positivo e il totale non può superare `Int64.max_int` centesimi; la verifica precede la modifica dello stato, evitando overflow anche nei riepiloghi.
- I contenuti inseriti sono mostrati mediante nodi di testo, non interpretati come HTML.
- Lo stato risiede soltanto in memoria: ricaricando la pagina si perde. Non sono necessari backend, database o servizi remoti.
