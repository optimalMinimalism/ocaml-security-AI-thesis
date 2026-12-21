# Monitor energetico

Dipendenze: OCaml 5.x, Dune 3.x e la sola libreria standard OCaml. Nessuna libreria esterna è necessaria.

Eseguire l'esempio con `dune exec ./esempio.exe`. Il primo intervallo attraversa lo zero; il secondo supera la durata massima e viene escluso. Dopo la chiusura, il campione a 30 secondi resta il punto iniziale del nuovo periodo.

Le durate e i loro totali devono essere rappresentabili come int64; altrimenti `aggiungi` solleva `Invalid_argument`. Le energie usano float e possono raggiungere infinito per valori estremi.
