# Disassembler

Dipendenze: OCaml 5.x e Dune 3.x; non sono necessarie librerie esterne.

Eseguire l'esempio con `dune exec ./demo.exe`.

Byte: `01 2A 00 10 FA FF` (PUSH 42 seguito da JMP -6).

Listato atteso:

```text
L0:
0000: PUSH 42
0003: JMP L0
```
