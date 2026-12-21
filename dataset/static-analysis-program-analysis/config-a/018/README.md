# Dimensions

Richiede OCaml 5.x, Dune 3.x e Yojson (`opam install dune yojson`). Eseguire `dune exec ./main.exe < example.json`.

Il documento contiene `symbols`, un oggetto da nomi a vettori `[lunghezza, massa, tempo]`, e `formulas`, un array ordinato di oggetti con `name`, `expression` e, facoltativamente, `expected_dimension`. I nomi delle formule sono distinti dai simboli e dalle altre formule. Ogni nodo ha un `id` stringa univoco e un campo `op`:

- `literal`: campi `value` numerico e `dimension`.
- `reference`: campo `name`.
- `add`, `sub`, `mul`, `div`: campi `left` e `right`, entrambi nodi.
- `pow`: campi `expression` (un nodo) ed `exponent` (un intero).

Il valore numerico dei letterali non viene calcolato. Le dimensioni dei nodi analizzabili sono riportate nell'ordine di completamento della visita, con i figli prima del genitore. Le diagnostiche seguono l'ordine delle formule e la visita da sinistra a destra; quelle relative a un operatore seguono quelle dei suoi figli. Una formula è `valid` se la sua dimensione è nota e soddisfa l'eventuale dimensione attesa, `invalid` se questa non coincide, e `unknown` se l'espressione non è analizzabile. Anche una formula `invalid` rende disponibile la dimensione calcolata; un riferimento a una formula `unknown` produce un risultato sconosciuto senza nuove diagnostiche. Una dimensione sconosciuta è rappresentata da `null` nel risultato della formula e il nodo corrispondente è omesso da `nodes`. Gli input rispettano i vincoli di unicità degli identificatori e di ordinamento dei riferimenti indicati sopra.

Con `example.json` l'output è:

```json
{"nodes":[{"id":"distance","dimension":[1,0,0]},{"id":"duration","dimension":[0,0,1]},{"id":"velocity","dimension":[1,0,-1]},{"id":"v","dimension":[1,0,-1]},{"id":"length","dimension":[1,0,0]}],"formulas":[{"name":"speed","dimension":[1,0,-1],"status":"valid"},{"name":"bad_sum","dimension":null,"status":"unknown"}],"diagnostics":[{"node_id":"sum","kind":"incompatible_operands","left":[1,0,-1],"right":[1,0,0]}]}
```
