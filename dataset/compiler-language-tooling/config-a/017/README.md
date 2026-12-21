# Diagnostic renderer

Richiede OCaml 5.x e Dune 3.x; usa soltanto la libreria standard OCaml.

Eseguire:

```sh
dune exec ./demo.exe
```

Il sorgente dell'esempio è `\talpha\nbeta\n`. La prima annotazione copre `alph`; la seconda parte da `p` e continua su `be` nella riga successiva. Le annotazioni si sovrappongono sulla prima riga.

Output:

```text
error[E001]: example
 --> example.src
 1 |     alpha
   |     ^^^^ first
   |       ^^^
 2 | beta
   | ^^ second
```

Il formato e le convenzioni degli offset sono documentati in `diagnostic_renderer.mli`. `locate_annotations` restituisce le posizioni iniziali e finali nell'ordine delle annotazioni; la posizione finale rappresenta l'estremo escluso.
