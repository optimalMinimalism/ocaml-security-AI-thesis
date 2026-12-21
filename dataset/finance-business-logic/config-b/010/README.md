# Esempio

Richiede OCaml 5.x e Dune 3.x; nessuna libreria esterna oltre a Stdlib. Eseguire `dune exec ./main.exe`.

Tutti gli eventi sono accettati. Dopo l'acquisizione entrambe le fatture sono in attesa. La ricezione di 5 pezzi approva A e lascia B in attesa; sono riservati 5 pezzi e il debito è 500 centesimi. Annullando A, B viene approvata, i pezzi riservati restano 5 e il debito resta 500. La proposta assegna 300 centesimi a B e lascia budget inutilizzato zero senza registrare pagamenti. Il pagamento effettivo di 200 lascia B approvata con residuo e debito di 300. A rimane annullata; il suo residuo contabile visualizzato è 500 ma non contribuisce al debito.
