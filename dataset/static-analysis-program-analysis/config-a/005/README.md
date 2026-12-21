# Effect_engine

Richiede OCaml 5.x, Dune >= 3.0 e Yojson. Le sole dipendenze aggiuntive alla libreria standard sono dune e yojson.

Con uno switch opam OCaml 5.x già attivo:

```sh
opam install 'dune>=3.0' yojson
dune build
dune exec ./main.exe -- example.json
```

Il risultato atteso dell'esempio è in `expected.json`; spaziatura e rientri JSON possono differire.

Uso come libreria:

```ocaml
let document = Yojson.Basic.from_file "example.json" in
let result = Effect_engine.run document in
Yojson.Basic.pretty_to_channel stdout result
```

L'input contiene sempre `functions`, `externals`, `updates` e `queries`, anche quando i relativi elenchi sono vuoti. Nomi, risorse, identificatori dei blocchi, ingressi e successori sono stringhe. Gli identificatori degli aggiornamenti vengono conservati come valori JSON; l'identificatore iniziale è la stringa `initial`. Si assumono soddisfatti i vincoli strutturali del problema, inclusa l'unicità dei nomi e degli identificatori dei blocchi.

L'estrazione visita solo i blocchi raggiungibili dall'ingresso, seguendo tutti i successori senza valutare condizioni. Ogni funzione mantiene effetti diretti e destinazioni di chiamata deduplicate. L'indice inverso viene ricostruito dopo ogni sostituzione atomica.

L'insieme da ricalcolare è la chiusura dei chiamanti delle funzioni sostituite nell'unione degli indici inversi precedente e successivo. Solo i suoi riepiloghi vengono azzerati. L'iterazione per unioni termina al minimo punto fisso, usando i riepiloghi esterni e quelli delle funzioni non interessate come valori fissi. Questo permette anche la rimozione degli effetti nei cicli ricorsivi. Gli snapshot precedenti sono mappe persistenti, quindi il confronto di `changed` considera esclusivamente il contenuto dei riepiloghi.

Nell'esempio `a` e `b` sono ricorsive e `caller` chiama `a`. Inizialmente tutte leggono e scrivono `x`, quindi la query produce `x`. La sostituzione di `b` elimina l'unica scrittura del ciclo: tutte e tre vengono ricalcolate e conservano soltanto la lettura, facendo scomparire il conflitto.

Nomi e insiemi sono ordinati tramite il confronto lessicografico delle stringhe OCaml. Le query conservano ordine e coppia originali, comprese le coppie con nomi uguali. Un aggiornamento vuoto produce `recalculated` e `changed` vuoti.
