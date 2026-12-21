Richiede OCaml 5.x e Dune 3.x; usa soltanto Stdlib. Eseguire `dune exec ./main.exe`.

Nell'esempio tutte le operazioni sono accettate. Dopo le acquisizioni A e B sono in attesa, con totale e residuo 500 ciascuna. La ricezione approva A e lascia B in attesa. L'annullamento porta A ad Annullata e approva B. La proposta assegna 300 a B e lascia budget inutilizzato pari a 0. Il pagamento di 200 lascia B approvata con residuo 300 e debito del fornitore pari a 300. Il residuo di una fattura annullata rimane consultabile, ma non contribuisce al debito.
