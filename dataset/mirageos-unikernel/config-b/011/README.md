# Avventura TCP

Un unikernel MirageOS con una sessione indipendente per connessione. Il mondo e la porta TCP sono configurati in `world.ml`; cambiare il valore di `World.port` e ricompilare per usare un'altra porta. I nomi degli oggetti sono confrontati esattamente come configurati, incluse maiuscole e minuscole. I comandi e le direzioni usano un confronto ASCII senza distinzione tra maiuscole e minuscole; i nomi UTF-8 degli oggetti sono conservati senza modificarli. Sono supportati anche i fine riga CRLF. Le risposte possono occupare più righe, ciascuna terminata da newline.

## Compilazione Unix

Con opam installato, creare uno switch OCaml 5 e installare Mirage:

```sh
opam switch create avventura 5.2.1
eval "$(opam env --switch=avventura)"
opam install mirage
mirage configure -t unix
make depend
make build
```

La configurazione Mirage genera i file di build necessari per il target selezionato. Avviare il binario Unix generato nella directory corrente; il suo nome è mostrato dall'output della build. Con la configurazione di rete Unix appropriata, collegarsi alla porta configurata, per esempio con `nc 127.0.0.1 2323`. L'indirizzo raggiungibile dipende dalle opzioni di rete del target Mirage utilizzate all'avvio.

## Esempio di sessione

Le righe precedute da `>` sono inviate dal client:

```text
Sei nell'atrio di una vecchia casa.
Uscite: NORD
Oggetti: chiave
> PRENDI chiave
Hai preso: chiave
> VAI nord
Ti sposti verso NORD.
Sei in una biblioteca silenziosa.
Uscite: SUD, EST
Oggetti: libro
> PRENDI libro
Hai preso: libro
> INVENTARIO
Inventario: chiave, libro
> VAI EST
Ti sposti verso EST.
Sei in un giardino illuminato dal sole.
Uscite: OVEST
Oggetti: nessuna
> ESCI
Arrivederci!
```

Una riga di comando non terminata da newline viene scartata alla chiusura della connessione. Le righe più lunghe di 65536 byte terminano la sessione con un errore.
