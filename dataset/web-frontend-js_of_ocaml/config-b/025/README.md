# Centro noleggi

Componente OCaml 5.x compilato in JavaScript, senza servizi esterni e senza persistenza.

## Compilazione e avvio

Con opam installato:

```sh
opam switch create . 5.2.1
opam install . --deps-only
eval $(opam env)
dune build main.bc.js
python3 -m http.server 8080
```

Aprire `http://localhost:8080/index.html`. Il server va avviato dalla directory del progetto, non da `_build`.

## Integrazione minima

```ocaml
open Js_of_ocaml

let avvia (contenitore : Dom_html.element Js.t) =
  Noleggi.mount contenitore [
    { Noleggi.id = "trapano"; nome = "Trapano";
      quantita_totale = 5; tariffa_giornaliera_centesimi = 1000 };
    { Noleggi.id = "scala"; nome = "Scala";
      quantita_totale = 2; tariffa_giornaliera_centesimi = 500 };
    { Noleggi.id = "levigatrice"; nome = "Levigatrice";
      quantita_totale = 3; tariffa_giornaliera_centesimi = 1500 };
  ]
```

Ogni chiamata a `mount` crea uno stato indipendente. Il catalogo è validato prima di modificare il contenitore. Il punto d'ingresso completo è `main.ml`.

## Semantica

- La prima pratica viene creata come bozza. Gli ID sono progressivi e non vengono riutilizzati.
- Gli editor mantengono gli inserimenti non applicati quando si cambia selezione. La lista mostra i dati salvati; il preventivo nell'editor riflette gli inserimenti correnti.
- Salva bozza non verifica la disponibilità. Conferma e Applica modifica verificano l'intero nuovo intervallo prima di modificare qualunque dato. Una conferma fallita conserva gli inserimenti nell'editor e mostra articolo, intervallo di giorni, quantità libera e carenza.
- Il preventivo salvato cambia con una modifica applicata prima del ritiro, poi resta invariato durante tutte le restituzioni. Il maturato comprende soltanto unità già restituite.
- Il catalogo mostra il minimo libero globale nell'intervallo scelto, senza escludere la selezione. Solo la verifica di modifica esclude la precedente occupazione della stessa pratica.
- Non esiste un orologio corrente: il ritiro è un evento registrato nel giorno iniziale salvato. Una restituzione può essere registrata dal giorno iniziale e in ordine non decrescente all'interno della pratica; più restituzioni nello stesso giorno sono consentite.
- Ogni restituzione può comprendere più attrezzature ed è applicata atomicamente. Le unità restituite occupano anche il giorno di rientro. Per coerenza con questa granularità giornaliera, tali unità non sono consegnabili ad altri noleggi nello stesso giorno.
- Il controllo fisico del ritiro considera la storia dei noleggi attivi e chiusi nel giorno del nuovo ritiro, non le sole prenotazioni. Le prenotazioni già confermate vengono conservate anche se un ritardo causa disponibilità negativa.
- I noleggi chiusi continuano a occupare correttamente i giorni storici. Le unità non ancora restituite restano occupate indefinitamente; il simbolo ∞ nei riepiloghi indica questa coda aperta.
- I calcoli di disponibilità visitano soltanto i punti di variazione dell'occupazione, non ogni giorno dell'intervallo.
- Giorni, quantità e tariffe sono interi OCaml non negativi rappresentabili dal backend; input fuori rappresentazione sono rifiutati esplicitamente. Gli importi usano aritmetica decimale esatta senza un limite fisso di cifre, evitando overflow e arrotondamenti JavaScript. Le durate inclusive sono calcolate con Int64, anche agli estremi degli interi OCaml.
- Tutti i testi inseriti sono aggiunti come testo DOM, mai interpretati come HTML.

La pagina include un esempio manuale completo con due prenotazioni sovrapposte, una modifica, due restituzioni parziali della prima pratica e disponibilità/importi attesi, oltre a una prova separata di ritardo e ritiro impedito.
