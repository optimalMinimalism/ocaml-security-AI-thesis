# Visualizzatore: analisi di liveness

Richiede OCaml 5.x, dune e yojson. Con un ambiente opam inizializzato:

```sh
opam switch create . 5.2.1
opam install . --deps-only
eval $(opam env)
dune build
dune exec ./main.exe -- example.json
```

Il risultato atteso è in `example.expected.json`; gli spazi e l'indentazione JSON possono differire.

La libreria espone:

```ocaml
val Liveness.analyze : Yojson.Basic.t -> Yojson.Basic.t
```

Esempio d'uso OCaml, collegando le librerie `liveness` e `yojson`:

```ocaml
let () =
  let input = Yojson.Basic.from_file "example.json" in
  let result = Liveness.analyze input in
  Yojson.Basic.pretty_to_channel stdout result;
  print_newline ()
```

L'output contiene `blocks`, con USE, DEF, IN e OUT, `instructions`, con live_before e live_after, e `dead_assignments`. Le liste sono ordinate lessicograficamente tramite `String.compare`. L'ordine originale delle istruzioni viene mantenuto durante l'analisi; soltanto i risultati sono ordinati per identificatore.

USE contiene le letture che precedono qualsiasi definizione della stessa variabile nel blocco. Le letture di un'assegnazione precedono la sua definizione, quindi `x := f(x)` può contribuire a USE. DEF contiene tutte le destinazioni assegnate.

Il punto fisso parte da insiemi vuoti e aggiorna tutti i blocchi, inclusi quelli irraggiungibili da entry. OUT è l'unione degli IN dei successori e IN = USE ∪ (OUT − DEF). I blocchi senza successori hanno OUT vuoto. Il dominio finito e la monotonia garantiscono la terminazione.

La scansione inversa di ogni blocco parte da OUT e applica, per ciascuna istruzione, live_before = uses ∪ (live_after − definizioni). Una destinazione assente da live_after segnala un'assegnazione morta. La segnalazione riguarda il programma originale: le assegnazioni segnalate non vengono eliminate e l'analisi non viene ripetuta dopo eventuali eliminazioni.

Le ripetizioni in uses vengono eliminate. Un input malformato produce Invalid_argument nella libreria; l'eseguibile scrive un messaggio su standard error ed esce con codice 1. Un numero errato di argomenti produce codice 2.
