# Constant_propagation

Richiede OCaml 5.x e Dune >= 3.0. Usa soltanto la libreria standard OCaml; nessuna libreria esterna. Dune è lo strumento di compilazione.

Esecuzione:

```sh
dune exec ./example.exe
```

L'interfaccia pubblica è in `constant_propagation.mli`. Uso:

```ocaml
let result = Constant_propagation.analyze program
```

`result.states` contiene ingresso e uscita di ogni blocco originale, inclusi quelli irraggiungibili. `Unreachable` è distinto da `Reachable` con valori tutti `Unknown`. `result.unreachable` elenca gli identificatori rimossi; `result.simplified` mantiene ingresso, variabili e identificatori dei blocchi conservati.

L'analisi usa una coda di lavoro e un reticolo con fondo irraggiungibile, costanti distinte e sommità sconosciuta. L'ingresso riceve sempre il contributo iniziale con tutte le variabili sconosciute, anche se ha archi entranti. I cicli sono elaborati fino al punto fisso. Somma e sottrazione usano direttamente gli operatori sugli int OCaml, compreso il loro comportamento in caso di overflow. La riscrittura aggiorna lo stato dopo ciascuna istruzione.

Nell'esempio, `five` vale 5 dopo il secondo assegnamento: il primo confronto diventa `jump split` e `dead` viene rimosso. `flag` è sconosciuta, quindi entrambi i rami di `split` sono raggiungibili. Le uscite di `left` e `right` hanno rispettivamente `x=10` e `x=20`; alla confluenza `x` diventa sconosciuta e anche `y` rimane sconosciuta.

L'eseguibile stampa tutti gli stati. In particolare:

```text
left
  IN  {five=5, flag=?, seed=4, x=?, y=?}
  OUT {five=5, flag=?, seed=4, x=10, y=?}
right
  IN  {five=5, flag=?, seed=4, x=?, y=?}
  OUT {five=5, flag=?, seed=4, x=20, y=?}
merge
  IN  {five=5, flag=?, seed=4, x=?, y=?}
  OUT {five=5, flag=?, seed=4, x=?, y=?}
dead
  IN  irraggiungibile
  OUT irraggiungibile
```

Il programma risultante stampato è:

```text
entry:
  seed := 4
  five := 5
  jump split
split:
  if flag = 0 then left else right
left:
  x := 10
  jump merge
right:
  x := 20
  jump merge
merge:
  y := x + 1
  return y
```
