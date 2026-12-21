# Diagnostic renderer

Richiede OCaml 5.x e Dune 3.x; non usa librerie esterne. Eseguire:

```sh
dune exec ./demo.exe
```

Il sorgente dell'esempio è `\talpha\nbeta\n`. Le annotazioni `[1,5)` e `[3,10)` si sovrappongono; la seconda attraversa l'a capo. Output:

```text
error[E001]: esempio
 --> demo.txt:1:5
1 |     alpha
  |     ^^^^ prima
  |       ^^^
2 | beta
  | ^^^ attraversa le righe
```

Le colonne sono visuali e numerate da uno; l'estremo finale è esclusivo. La rappresentazione completa, inclusa la gestione degli a capo e delle finestre, è documentata nell'interfaccia. Ogni annotazione occupa una riga di sottolineatura propria, così anche i messaggi non si sovrappongono. I messaggi e i nomi dei file sono inseriti letteralmente: usare testo su una sola riga per preservare l'impaginazione mostrata.
