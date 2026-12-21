# Revision boundary

Dipendenze: OCaml 5.x, libreria Unix distribuita con OCaml, Dune 3.x e `/bin/sh` per la sola dimostrazione.

Dalla radice del progetto:

```sh
dune exec ./demo.exe
```

Il confine atteso è `rev2 -> rev3`. Il registro mostra gli estremi e poi le revisioni intermedie effettivamente verificate. Gli script dell'esempio vengono invocati tramite `/bin/sh` e non richiedono il permesso di esecuzione.

La ricerca assume una transizione monotona: non verifica tutte le revisioni e non rileva necessariamente transizioni non monotone. Le directory possono essere relative alla directory corrente del chiamante; il percorso del programma deve essere assoluto. Le uscite sono raccolte in file temporanei e lette integralmente in memoria.
