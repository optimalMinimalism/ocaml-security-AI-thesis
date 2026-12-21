# Music_codec

Dipendenze: OCaml 5.x, Dune 3.x e sola libreria standard OCaml. Nessuna libreria aggiuntiva.

Eseguire l'esempio con `dune exec ./example.exe`.

Il formato usa `OSEQ`, versione 1, risoluzione unsigned a 16 bit e numero di eventi unsigned a 32 bit. Tutti i campi multibyte sono little-endian. La risoluzione e il tempo possono essere zero: il codec applica i soli limiti numerici del formato. I tempi assoluti sono non negativi e non decrescenti; ogni delta deve rientrare in 32 bit unsigned. L'ordine degli eventi simultanei viene conservato.

`decode` legge una sola sequenza dall'offset indicato e restituisce il numero di byte consumati, senza richiedere che il resto dell'input sia vuoto. Le posizioni degli errori di decodifica sono offset assoluti nell'input; per dati incompleti la posizione è la fine dell'input. In codifica le posizioni indicano gli offset previsti nell'output. Un offset di decodifica non valido è una struttura non riconosciuta.
