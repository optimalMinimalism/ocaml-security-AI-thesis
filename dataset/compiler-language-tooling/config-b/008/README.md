# Disassembler della VM

Dipendenze: OCaml 5.x e Dune 3.x; il codice usa soltanto la libreria standard di OCaml.

Eseguire l'esempio con:

```sh
dune exec ./demo.exe
```

Byte dell'esempio, in esadecimale: `01 2A 00 10 FA FF`. L'istruzione `PUSH` contiene 42; `JMP` contiene lo spostamento -6, relativo all'offset 6.

Listato atteso:

```text
L0:
0000: PUSH 42
0003: JMP L0
```

La stringa restituita non contiene un newline finale. In caso di errore, `offset` indica l'inizio dell'istruzione non valida o del salto non valido.
