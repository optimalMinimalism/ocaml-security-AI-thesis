# Spese in OCaml

Richiede OCaml 5.x, OPAM, Dune, js_of_ocaml e js_of_ocaml-ppx. Python 3 serve soltanto per il server statico dell'esempio.

Dalla directory del progetto, con uno switch OCaml 5.x attivo:

```sh
opam install . --deps-only
opam exec -- dune build main.bc.js
python3 -m http.server 8000
```

Aprire http://localhost:8000/index.html. Il JavaScript generato è `_build/default/main.bc.js`. Per distribuire la pagina si può copiare questo file accanto a `index.html`, aggiornando di conseguenza l'attributo `src`.

Il componente espone `Spese.mount : Dom_html.element Js.t -> unit`. Ogni chiamata crea uno stato indipendente e inizialmente vuoto. Lo stato resta in memoria e si perde ricaricando la pagina. Il rendering usa nodi di testo per i dati inseriti.

I nomi vengono conservati nello stato dopo la rimozione degli spazi alle estremità; nomi vuoti o identici sono rifiutati. Un coinquilino coinvolto come pagante o partecipante in una spesa non può essere rimosso finché quella spesa esiste.

Gli importi e i calcoli monetari usano Int64, senza numeri in virgola mobile. Ogni importo e il totale devono rientrare in 9.223.372.036.854.775.807 centesimi. Gli inserimenti che superano questa capacità vengono rifiutati con un messaggio. L'importo va scritto come sequenza di cifre decimali positive, senza separatori.

## Esempio manuale

1. Aggiungere nell'ordine Anna, Bruno e Carla.
2. Registrare “Spesa alimentare”: importo `1000`, pagante Anna, partecipanti Anna, Bruno e Carla.
3. Registrare “Prodotti pulizia”: importo `501`, pagante Carla, partecipanti Anna e Bruno.

La prima spesa assegna 334 centesimi ad Anna e 333 ciascuno a Bruno e Carla. La seconda assegna 251 centesimi ad Anna e 250 a Bruno; Carla paga senza partecipare alla ripartizione. L'ordine dei clic sulle caselle non cambia l'ordine di assegnazione dei residui: conta l'ordine di inserimento dei coinquilini.

Totale atteso: **15,01 €**.

| Coinquilino | Pagato | Quota dovuta | Saldo |
| --- | ---: | ---: | ---: |
| Anna | 10,00 € | 5,85 € | 4,15 € |
| Bruno | 0,00 € | 5,83 € | -5,83 € |
| Carla | 5,01 € | 3,33 € | 1,68 € |

I saldi sommano a zero. Eliminando una spesa, totale, quote e saldi vengono ricalcolati immediatamente.
