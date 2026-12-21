# Nursery CSV

Richiede OCaml 5.x, dune 3.x e la libreria `csv`. Installare le dipendenze con `opam install . --deps-only`, quindi eseguire `dune exec ./example.exe`.

L'esempio importa una denominazione su due righe, un prezzo assente e una quantità non valida. Esporta i due record validi e segnala l'errore del record logico 4 su stderr. La numerazione dei record parte da 1 e include l'intestazione. Quantità e prezzi accettano un segno opzionale; il prezzo richiede esattamente due cifre dopo la virgola. I campi mancanti producono errori di record; le colonne aggiuntive sono ignorate.
