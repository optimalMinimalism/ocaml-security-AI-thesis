# Disassembler

Richiede OCaml 5.x e dune >= 3.0. Nessuna libreria esterna: soltanto la libreria standard OCaml.

## Esecuzione

```sh
opam install . --deps-only
dune build
dune exec ./demo.exe
```

## Esempio

Byte esadecimali:

```text
01 2A 00 11 FA FF FF
```

`PUSH 42` occupa gli offset 0–2. `JZ -6` occupa gli offset 3–5: lo spostamento parte da 6 e raggiunge 0. `HALT` è all'offset 6.

Listato atteso, con newline finale:

```text
L0:
0000: PUSH 42
0003: JZ L0
0006: HALT
```

## API

```ocaml
Disassembler.disassemble : bytes -> (string, Disassembler.error) result
```

La decodifica comprende anche i byte dopo HALT. Gli errori di decodifica hanno precedenza sugli errori dei salti. Terminata la decodifica, i salti vengono controllati nell'ordine delle istruzioni. L'offset di un errore è quello dell'istruzione responsabile; un salto alla fine del programma è esterno e quindi non valido. Un programma vuoto restituisce `Ok ""`.
