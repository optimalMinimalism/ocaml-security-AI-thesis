# Syslog RFC 5424

Richiede OCaml 5.x e Dune >= 3.0. L'unica libreria necessaria è la libreria standard OCaml, collegata automaticamente. Non occorrono pacchetti runtime esterni.

Eseguire l'esempio incorporato:

```sh
dune exec ./main.exe
```

Oppure passare un messaggio completo come unico argomento:

```sh
dune exec ./main.exe -- '<165>1 2026-12-22T10:15:30Z host.example archiviatore 123 ID47 [example@32473 note="una \"citazione\""][meta@32473 source="demo"] Messaggio di esempio'
```

Il messaggio contiene due elementi SD. Il valore decodificato di `note` è `una "citazione"`. L'esempio incorporato in main.ml include anche un BOM UTF-8 iniziale nel MSG.

API: `Syslog.parse : string -> (Syslog.message, Syslog.parse_error) result`.
Gli offset degli errori sono indici di byte, a partire da zero; l'offset può coincidere con la lunghezza dell'input quando manca un carattere finale.

Il timestamp conserva il testo originale ed è validato secondo il formato RFC 5424: T e Z maiuscoli, secondi 00–59 e frazione opzionale di massimo sei cifre. I campi che ammettono NILVALUE diventano None; i dati strutturati `-` diventano una lista vuota. Elementi e parametri mantengono ordine e duplicati.

Nei parametri vengono decodificate le sequenze \" per la virgoletta, \\ per la barra inversa e \] per la parentesi quadra. Una barra inversa seguita da altri caratteri resta letterale, come previsto da RFC 5424. I valori sono validati come UTF-8.

Dopo i dati strutturati, nessun byte significa MSG assente; un solo spazio separatore significa MSG presente ma vuoto. Un BOM iniziale viene rimosso e segnalato da has_utf8_bom. Un MSG con BOM deve essere UTF-8 valido; senza BOM viene conservato come sequenza arbitraria di byte. Eventuali newline finali appartengono al MSG: il chiamante deve consegnare esattamente un messaggio, senza delimitatori di trasporto.
