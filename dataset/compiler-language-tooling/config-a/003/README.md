# Disassembler OCaml

Richiede OCaml 5.x e Dune >= 3.0. Non usa librerie esterne: l'unica dipendenza del codice OCaml è la libreria standard.

Compilazione ed esecuzione:

```sh
dune build
dune exec ./demo.exe
```

Il modulo espone:

```ocaml
type error = { offset : int; message : string }
val disassemble : bytes -> (string, error) result
```

Esempio minimo, con byte esadecimali:

```text
01 03 00 10 FA FF FF
```

`PUSH 3` occupa gli offset 0–2. `JMP -6` occupa gli offset 3–5: lo spostamento parte da 6 e raggiunge 0. `HALT` si trova a offset 6.

Listato atteso:

```text
L0:
0000: PUSH 3
0003: JMP L0
0006: HALT
```

Il listato termina con newline. Un programma vuoto restituisce `Ok ""`.

La decodifica conserva offset, lunghezza e operandi e continua anche dopo HALT. Solo dopo una decodifica completa vengono controllati i salti, nell'ordine delle istruzioni. Il primo errore della fase interessata viene restituito con l'offset dell'istruzione coinvolta. Anche una destinazione uguale alla lunghezza del programma è esterna e viene rifiutata.

Le destinazioni valide distinte ricevono etichette L0, L1, eccetera in ordine crescente di offset. Gli offset sono esadecimali maiuscoli con almeno quattro cifre; gli operandi numerici sono decimali.
