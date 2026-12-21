# Definite assignment

Richiede OCaml 5.x e Dune 3.x. L'unica libreria necessaria è la libreria standard di OCaml; non sono necessarie librerie esterne.

Eseguire l'esempio con:

```sh
dune exec ./example.exe
```

Output previsto:

```text
assign: IN={condition} OUT={condition, x}
entry: IN={condition} OUT={condition}
exit: IN={condition} OUT={condition}
join: IN={condition} OUT={condition}
skip: IN={condition} OUT={condition}
diagnostic: block=exit position=0 variable=x
diagnostic: block=join position=0 variable=x
```

L'assegnamento di `x` avviene solo nel ramo `assign`. L'arco da `join` a `entry` forma un ciclo; il predecessore esterno dell'ingresso resta comunque incluso nell'intersezione. Le due letture di `x` nell'unica istruzione di `join` producono una sola diagnostica.
