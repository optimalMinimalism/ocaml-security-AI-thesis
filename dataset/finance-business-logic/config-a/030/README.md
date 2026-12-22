Richiede OCaml 5.x e Dune >= 3.0. Nessuna libreria esterna.

Esecuzione:

```sh
dune exec ./main.exe
```

L'esempio incassa 10000 centesimi: commissione 1000, netto 9000. Al giorno 2 maturano 7200 disponibili e 1800 di riserva; il pagamento impegna 7200. Il reso di 2000 al giorno 3 riduce il netto di 1800: la riserva scende a 1440 e il disponibile a -1440, mentre il pagamento resta pendente. Il venditore viene sospeso. Il fallimento restituisce 7200 al giorno 4. Al giorno 5 lo svincolo porta il disponibile a 7200; la nuova richiesta viene rifiutata per sospensione.

Ogni movimento include variazioni firmate dei cinque saldi. I resi sono collegati all'ID evento e all'ordine; le riserve usano come identificativo l'ID ordine. Anche movimenti con importo zero sono registrati, per conservare le transizioni di fase. Le sospensioni e riattivazioni producono movimenti amministrativi senza variazioni monetarie.

I giorni possono essere interi negativi. Gli eventi devono essere ordinati e avere identificativi univoci. Configurazioni invalide, violazioni di questi prerequisiti e superamenti della capacita numerica sollevano Invalid_argument; non restituiscono un risultato parziale. Gli errori funzionali degli eventi sono invece raccolti nel risultato.
