# Quaderno di logica proposizionale

Dipendenze: OCaml 5.x, Dune >= 3.0 e Yojson (modulo Yojson.Basic).

Installazione in un ambiente opam con OCaml 5.x:

```sh
opam install dune yojson
```

Compilazione ed esecuzione:

```sh
dune build
dune exec ./main.exe -- example.json
```

Senza argomenti, il programma legge il documento JSON da standard input. In caso di errore stampa un oggetto con campo `error` e termina con codice 1.

L'esempio restituisce:

```json
{
  "conclusion": "A -> A",
  "used_globals": []
}
```

Uso dalla libreria:

```ocaml
let result = Proof_checker.check (Yojson.Basic.from_file "example.json")
```

`check` restituisce `Ok` con `conclusion` e `used_globals`, oppure `Error` con percorso e motivo. Gli identificatori globali usati sono unici e ordinati secondo String.compare. Le ipotesi locali non compaiono nell'output.

Gli atomi seguono la sintassi `[A-Za-z_][A-Za-z0-9_']*`; `false` è riservato. Sono ammessi spazi, tabulazioni e ritorni a capo. La congiunzione associa a sinistra e ha precedenza maggiore dell'implicazione, che associa a destra. Il confronto delle formule è strutturale.

Le ipotesi introdotte da `imp_intro` sono attive soltanto nel relativo `body`. Un identificatore già attivo, globale o locale, viene rifiutato; identificatori uguali in rami disgiunti sono consentiti. Lo scaricamento è ammesso anche quando l'ipotesi non viene usata.

La visita è deterministica: `globals` viene validato prima di `proof`; i figli sono visitati nell'ordine `left`, `right` e `fn`, `arg`. Le condizioni delle regole vengono controllate dopo la visita dei relativi figli. Ogni errore interrompe il controllo. Le chiavi duplicate vengono rifiutate; i campi aggiuntivi vengono ignorati. I percorsi dei nodi hanno forma `$.proof.body.arg`.
