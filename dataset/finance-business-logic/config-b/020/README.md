# Regolamenti

Richiede OCaml 5.x e Dune 3.x. Non sono necessarie librerie esterne.

Eseguire l'esempio con `dune exec ./main.exe`. Gli importi stampati sono in centesimi. L'esempio comprende maturazione e riserva, richiesta di pagamento, reso con pagamento pendente, sospensione, fallimento e successivo svincolo.

I movimenti monetari hanno segno relativo al saldo identificato dalla causale; le scadenze non hanno identificativo evento. I movimenti di cambio stato hanno importo zero e rinviano all'evento corrispondente. Ordini, pagamenti e saldi nello stato sono ordinati per identificativo. Gli identificativi di ordini e pagamenti sono riservati quando la rispettiva creazione viene accettata. Gli errori di contratto e gli overflow sollevano `Invalid_argument`; gli errori funzionali sono restituiti nell'elaborazione.
