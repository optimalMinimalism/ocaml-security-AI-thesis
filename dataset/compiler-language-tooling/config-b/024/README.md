# Infix_parser

Requisiti: OCaml 5.x e Dune >= 3.0. L'unica libreria usata è la libreria standard OCaml; nessun pacchetto OCaml aggiuntivo.

Eseguire l'esempio:

```sh
dune exec ./main.exe
```

Il modulo espone configurazione, AST, intervalli ed errori. Uso minimo:

```ocaml
let result = Infix_parser.parse Main.operators "a + b"
```

`Main.operators` è la tabella dimostrativa di `main.ml`; nelle applicazioni definire la propria lista di `Infix_parser.operator` e passarla direttamente a `parse`.

L'eseguibile mostra gli AST completi con intervalli. In particolare:

- `a + b + c` produce il raggruppamento `(a + b) + c`.
- `a ^ b ^ c` produce il raggruppamento `a ^ (b ^ c)`.
- `(a + b) ^ c < d` mostra precedenze e parentesi.
- `a < b < c` produce `Errore [6,7): Catena non associativa alla precedenza 5: usare parentesi esplicite`.

Gli intervalli sono offset di byte, iniziale incluso e finale escluso. Gli errori a fine input hanno intervallo `[lunghezza,lunghezza)`. Gli errori di configurazione hanno intervallo assente. Le parentesi estendono l'intervallo del nodo racchiuso senza aggiungere nodi all'AST. La configurazione viene validata prima della tokenizzazione; la tokenizzazione dell'intero testo precede l'analisi sintattica.
