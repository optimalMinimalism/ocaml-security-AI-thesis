# Recipe_json

Richiede OCaml 5.x, dune e yojson.

```sh
opam install . --deps-only
 dune build
 dune exec ./example.exe
```

L'esempio serializza una ricetta con quantità numerica e testuale, poi rilegge il testo JSON e verifica l'uguaglianza con l'originale. Conserva ordine delle liste, alternative, nota vuota e nota assente.

Per importare un file:

```ocaml
let result = Recipe_json.of_json (Yojson.Safe.from_file "ricetta.json")
```

`of_json` restituisce errori strutturati per lo schema; gli errori sintattici del testo JSON e gli errori di I/O sono gestiti dal chiamante intorno a `Yojson.Safe.from_file`.

I campi sconosciuti vengono ignorati. I campi previsti duplicati vengono rifiutati. `note` assente significa `None`; `note: ""` significa `Some ""`; `null` non è una nota valida. Nessun vincolo di positività viene imposto a porzioni o quantità.

Le quantità numeriche usano `float` OCaml: gli interi JSON sono accettati e convertiti, con l'eventuale arrotondamento IEEE 754. Valori non finiti sono rifiutati. Il numero di porzioni deve essere un intero rappresentabile come `int` OCaml.
