# Configuratore booleano OCaml

## Requisiti e avvio

- OCaml 5.x.
- Dune >= 3.0, soltanto come sistema di compilazione.
- Nessuna libreria esterna: il codice usa esclusivamente la libreria standard.

```sh
dune build
dune exec ./example/main.exe
dune runtest
```

La libreria Dune si chiama `configurator`; i moduli sono accessibili come `Configurator.Syntax`, `Configurator.Parser`, `Configurator.Solver` e `Configurator.Session`.

## API minima

```ocaml
open Configurator

let start () =
  match Session.create
    "feature a; feature b; constraint requires: a -> b; default b = false;"
  with
  | Error error -> Error error
  | Ok session ->
      let response = Session.apply session (Session.Choose ("a", true)) in
      let view = Session.inspect session in
      Ok (session, response, view)
```

`Session.create` distingue diagnostiche sintattiche/semantiche da incompatibilita' iniziali. `Session.apply` restituisce risultati strutturati senza stampare. Una classificazione `Fixed(value, Explicit id)` rappresenta una scelta esplicita, `Fixed(value, Derived items)` un valore logicamente forzato; `Free` indica che entrambi i valori restano possibili. `proposal` e' una configurazione completa suggerita, non una raccolta di nuove scelte.

Le diagnostiche lessicali/sintattiche riportano posizione a partire da uno; quelle semantiche includono il nome coinvolto. Le dichiarazioni possono riferirsi a caratteristiche dichiarate successivamente. Le parole `feature`, `constraint`, `default`, `true`, `false` sono riservate. Non sono previsti commenti nel DSL. CRLF e CR sono riconosciuti come interruzioni di riga; un tab incrementa la colonna di uno.

## Esempio eseguito

```text
feature a;
feature b;
feature c;
constraint implication: a -> b;
constraint incompatibility: !(b && c);
default c = true;
```

1. `Inspect`: tutte le caratteristiche sono libere; proposta `a=false, b=false, c=true`. Export viene respinto con l'elenco delle tre caratteristiche libere.
2. `Choose(a,true)`: accettata come `choice:1`. `b=true` deriva da `constraint:implication` e `choice:1`; `c=false` deriva anche da `constraint:incompatibility`.
3. `Choose(c,true)`: respinta come `choice:2`. Il nucleo contiene `constraint:implication`, `constraint:incompatibility`, `choice:1(a=true)` e `choice:2(c=true)`. Lo stato precedente resta invariato.
4. `Remove(a)`: accettato; tutte le caratteristiche tornano libere.
5. `Undo`: ripristina `choice:1` e le sue conseguenze.
6. `Export`: riesce con `a=true, Explicit(1)`, `b=true, Derived[...]`, `c=false, Derived[...]`.

L'eseguibile stampa i nuclei e tutte le provenienze complete.

## Semantica e procedimento

Il dominio completo viene enumerato esattamente, fino a 2^16 assegnazioni. L'ordine e' quello delle dichiarazioni, con `false` prima di `true`. `Solver.models` consente anche di interrogare tutte le configurazioni compatibili con qualsiasi sottoinsieme dei vincoli. Le assegnazioni sono astratte e non modificabili tramite l'API.

Per incompatibilita' e spiegazioni, un algoritmo di cancellazione visita gli elementi nell'ordine dei vincoli dichiarati seguito dalle scelte attive. Rimuove un elemento se l'incompatibilita' persiste. Per monotonia, il risultato e' minimale per inclusione, non necessariamente di cardinalita' minima. Ogni verifica usa l'intero dominio, non solo i modelli dei vincoli completi. Nelle spiegazioni l'opposto del valore spiegato e' un'assunzione fissa, esclusa dagli elementi riportati.

Le scelte hanno identificatori interi crescenti, separati dalle etichette mediante il costruttore `Choice`. Anche un tentativo incompatibile riceve un nuovo identificatore; Undo non riutilizza identificatori. Il nucleo di rifiuto contiene il candidato con nome e valore, permettendone la verifica. Una scelta sostitutiva non include la precedente nel nucleo.

Solo Choose e Remove riusciti e non banali aggiungono una voce alla storia. Undo ripristina una vista immutabile gia' calcolata per lo stesso modello: classificazioni, spiegazioni e proposta sono quindi esattamente quelle dello stato ripristinato. Inspect, Export, rifiuti e scelte identiche non alterano la storia. La proposta massimizza il numero di default soddisfatti, con spareggio lessicografico esplicito; i default non partecipano mai ai nuclei o alle forzature.

L'implementazione e' destinata a piccoli modelli: le scansioni esatte e le minimizzazioni possono diventare costose con molti vincoli. Le sessioni sono mutabili e non vanno condivise fra domini concorrenti senza sincronizzazione esterna.
