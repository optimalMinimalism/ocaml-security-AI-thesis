# Analisi dimensionale

Richiede OCaml 5.x, Dune >= 3.8 e Yojson (`opam install dune yojson`). Esecuzione:

```sh
dune exec ./main.exe < example-input.json
```

Il modulo `Dimensions` espone i tipi e `analyze : document -> report`. I literal nell'API contengono solo la dimensione: il valore numerico JSON viene verificato e ignorato, senza calcoli numerici. Gli esponenti intermedi devono rientrare negli interi OCaml.

## Formato JSON

`s‍ymbols` (senza il carattere invisibile: la chiave effettiva è `symbols`) è un oggetto da nomi a vettori `[lunghezza, massa, tempo]`. `formulas` è un array ordinato di oggetti con `name`, `expression` e `expected_dimension` facoltativa. Ogni nodo ha `id` stringa univoco e `type`:

- `literal`: campi `value` numerico e `dimension`.
- `reference`: campo `name`.
- `add`, `sub`, `mul`, `div`: campi `left` e `right`, entrambi nodi.
- `pow`: campi `expression` (nodo) ed `exponent` (intero).

I nomi delle formule sono distinti fra loro e dai simboli iniziali; non sono ammessi riferimenti a formule successive. L'input deve rispettare queste precondizioni e l'unicità degli ID. Un riferimento a un nome assente produce una diagnostica. Una formula precedente sconosciuta è invece riconosciuta ma propaga la dimensione sconosciuta senza ulteriori diagnostiche.

Il rapporto contiene `nodes` per i soli nodi con dimensione nota, in ordine di completamento della visita postorder sinistra-destra; `formulas` nell'ordine originale, con dimensione `null` se sconosciuta e stato `valid`, `invalid` (dimensione attesa incompatibile) o `unknown` (espressione non analizzabile); e `diagnostics` in ordine di visita. Le diagnostiche di dimensione attesa sono associate all'ID della radice e riportano `expected` e `actual`. Un risultato calcolato ma `invalid` resta utilizzabile. Gli errori JSON o di formato producono un messaggio su stderr e codice d'uscita diverso da zero.

L'input e il rapporto di esempio sono in `example-input.json` e `example-output.json`.
