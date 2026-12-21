# Quaderno di deduzione naturale

## Dipendenze e comandi

Servono OCaml 5.x, Dune >= 3.0 e Yojson (modulo `Yojson.Basic`). La sola dipendenza OCaml esterna del codice è Yojson.

```sh
opam switch create . 5.2.1
opam install dune yojson
eval $(opam env)
dune build
dune runtest
dune exec ./main.exe -- example.json
# In alternativa:
cat example.json | dune exec ./main.exe
```

L'esempio restituisce:

```json
{"conclusion":"(A -> A)","used_globals":[]}
```

## API

```ocaml
val Proof_checker.check : Yojson.Basic.t -> (Yojson.Basic.t, string) result
```

Il successo contiene `conclusion` e `used_globals`. Le formule sono stampate con parentesi esplicite; gli identificatori globali sono distinti e ordinati lessicograficamente. Un errore restituisce `Error "percorso: motivo"`; il programma CLI lo stampa come `{"error":"..."}` e termina con codice 1.

Gli atomi seguono `[A-Za-z_][A-Za-z_0-9']*`; `false` è riservato. Sono ammessi spazi, tabulazioni e ritorni a capo. `&` associa a sinistra e ha precedenza maggiore di `->`, che associa a destra. Gli identificatori delle ipotesi sono stringhe JSON, indipendenti dai nomi degli atomi.

I campi mancanti, duplicati o non previsti vengono rifiutati. Si controllano prima la struttura e i metadati del nodo, poi i figli nell'ordine specificato; l'applicabilità della regola viene verificata dopo le sue premesse. Per `false_elim`, il target viene analizzato dopo aver controllato la premessa. I globali vengono analizzati nell'ordine del documento prima della derivazione. Non viene eseguita alcuna ricerca automatica.

L'ambiente è immutabile: un'ipotesi locale è visibile soltanto nel proprio `body`. I nomi già attivi, inclusi quelli globali, non possono essere riutilizzati. Rami disgiunti possono introdurre lo stesso nome. Le dipendenze registrano soltanto i globali effettivamente citati dalle premesse, non quelli semplicemente dichiarati.
