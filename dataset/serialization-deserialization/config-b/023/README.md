# Archivio PXL1

Requisiti: OCaml 5.x e Dune >= 3.0. Nessuna libreria OCaml esterna: il modulo usa soltanto la libreria standard.

Compilazione ed esempio di due righe:

```sh
dune build
dune exec ./main.exe
```

`Indexed_image.encode` restituisce una stringa binaria; `Indexed_image.decode` ricostruisce l'immagine. Entrambe restituiscono `Error messaggio` per dati non conformi. Gli indici di riga, colonna e sequenza nei messaggi partono da zero.

La scrittura conserva l'ordine della palette, usa interi little-endian e divide le sequenze a 255 pixel. La lettura accetta anche sequenze adiacenti dello stesso indice e controlla l'intero flusso prima di allocare la matrice. Come per le normali allocazioni OCaml, immagini valide troppo grandi per la memoria disponibile possono sollevare `Out_of_memory`.
