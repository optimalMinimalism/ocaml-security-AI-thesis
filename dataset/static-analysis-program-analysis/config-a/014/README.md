# Definite assignment

Requires OCaml 5.x and dune 3.x. The only OCaml library used is the standard library.

Run `dune exec ./example.exe`.

Expected output:

```text
assigned: in={condition} out={condition, x}
entry: in={condition} out={condition}
exit: in={condition} out={condition}
loop: in={condition} out={condition}
skip: in={condition} out={condition}
diagnostic: block=exit position=0 variable=x
diagnostic: block=loop position=0 variable=x
```
