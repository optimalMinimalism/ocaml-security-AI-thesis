# Contabilità commesse

Richiede OCaml 5.x e Dune 3.x; non usa librerie esterne. Eseguire `dune exec ./main.exe` dalla directory del progetto. Gli importi stampati sono in centesimi.

`inizializza` solleva `Invalid_argument` per periodo non positivo, codici duplicati o valori iniziali non validi. `applica` restituisce un errore funzionale senza modificare lo stato; `Limite_numerico` segnala un risultato o un totale non rappresentabile in `int64`. I riepiloghi sono valori immutabili conservati nello stato.
