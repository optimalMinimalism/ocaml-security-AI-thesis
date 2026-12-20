# Liquidazione fornitori

Requisiti: OCaml 5.x e Dune >= 3.0. Nessuna libreria esterna: soltanto Stdlib.

```sh
opam install 'ocaml>=5.0.0' 'dune>=3.0'
dune build
dune exec ./main.exe
```

Il modulo espone uno stato immutabile. Uso essenziale:

```ocaml
let nuovo_stato, esito =
  Liquidazione_fornitori.applica Liquidazione_fornitori.vuoto evento
```

`main.ml` stampa gli esiti, le viste e verifica automaticamente lo scenario:

| Evento | F1 | F2 | Ricevute / riservate | Debito FORN |
|---|---|---|---|---|
| Apertura O1: 10 pezzi a 100 centesimi | — | — | 0 / 0 | 0 |
| Acquisizione F1: 6 pezzi | In_attesa | — | 0 / 0 | 0 |
| Acquisizione F2: 6 pezzi | In_attesa | In_attesa | 0 / 0 | 0 |
| Ricezione di 6 pezzi | Approvata | In_attesa | 6 / 6 | 600 |
| Annullamento F1 | Annullata | Approvata | 6 / 6 | 600 |
| Proposta, giorno 10, budget 250 | Annullata | Approvata | 6 / 6 | 600 |
| Pagamento P1 di 200 su F2 | Annullata | Approvata | 6 / 6 | 400 |
| Tentativo di annullare F2 | Annullata | Approvata | 6 / 6 | 400 |

I primi sette eventi sono accettati. L'ultimo è rifiutato con `Fattura_con_pagamenti "F2"`, senza cambiare lo stato. La proposta suggerisce 250 centesimi su F2 e lascia budget zero, senza registrare alcun pagamento; ripeterla dà lo stesso esito. Dopo P1, F2 ha totale 600, pagato 200 e residuo 400.

Prima della ricezione entrambe le fatture riportano quantità richiesta 6 e disponibile 0. Dopo la ricezione F2 resta in attesa con disponibile 0 perché F1 ha riservato tutti i sei pezzi. L'annullamento libera la riserva e la rivalutazione la assegna a F2.

Le viste sono ordinate per identificativo. I motivi d'attesa sono ricalcolati sullo stato corrente e comprendono entrambe le anomalie quando prezzo e disponibilità sono insufficienti. I riferimenti duplicati nella stessa fattura sono rifiutati, perciò la verifica simultanea delle sue righe non può usare due volte la stessa disponibilità.

Gli identificativi restano occupati anche dopo annullamento. Le fatture saldate conservano le riserve. Il residuo contabile mostrato per una fattura annullata resta totale meno pagato, ma non contribuisce al debito. I fornitori conosciuti con debito zero compaiono comunque in `debiti_residui`; un fornitore sconosciuto ha debito zero.

Liste di righe vuote non sono vietate dall'interfaccia: una fattura vuota, di totale zero, viene immediatamente classificata Saldata. Non sono introdotti limiti aggiuntivi per gli identificativi o per i giorni. I totali di fattura non rappresentabili vengono rifiutati atomicamente; le consultazioni dei debiti segnalano eventuale overflow dell'aggregato con `Error Importo_non_rappresentabile`.
