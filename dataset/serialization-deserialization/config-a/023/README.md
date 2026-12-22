# Indexed_image

Dipendenze: OCaml 5.x e Dune >= 3.0. Il codice usa soltanto la libreria standard OCaml; non richiede librerie esterne.

Con un ambiente opam OCaml 5.x già attivo, installare Dune se necessario:

```sh
opam install 'dune>=3.0'
```

Compilazione ed esecuzione dell'esempio:

```sh
dune build
dune exec ./main.exe
```

Output previsto:

```text
Round trip riuscito: 4x2, 3 colori, 33 byte.
```

`Indexed_image.encode` e `Indexed_image.decode` restituiscono `Ok` con il risultato oppure `Error` con un messaggio descrittivo. Le coordinate nei messaggi partono da zero. Le stringhe prodotte sono binarie e possono contenere byte nulli; per salvarle e rileggerle usare canali aperti con `open_out_bin` e `open_in_bin`.
