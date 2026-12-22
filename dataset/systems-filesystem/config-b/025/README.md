# Folder_sync

Richiede OCaml 5.x, Dune >= 3.0 e Yojson. Librerie usate: Stdlib, Unix (incluse in OCaml), Yojson.Basic (pacchetto `yojson`).

```sh
opam install 'ocaml>=5.0' 'dune>=3.0' yojson
dune build
sh example.sh
```

## CLI

```sh
dune exec ./main.exe -- /assoluta/sinistra /assoluta/destra /assoluta/stato plan
dune exec ./main.exe -- /assoluta/sinistra /assoluta/destra /assoluta/stato choose documenti/testo.txt left
dune exec ./main.exe -- /assoluta/sinistra /assoluta/destra /assoluta/stato apply
```

Tutti i risultati sono JSON. Piano, conflitti e operazioni sono ordinati per percorso. `source` indica il lato scelto: se il file è assente, viene eliminato dall'altro lato. Le voci `agreed` di apply aggiornano il riferimento senza scrivere nelle raccolte. I confronti sono fra contenuti binari completi, non hash né timestamp.

Codici CLI: 0 successo (plan può contenere conflitti), 1 errore, 2 uso errato, 3 apply con conflitti rimasti ma senza errori operativi. I conflitti con scelta valida rimangono nel piano come `resolve` fino all'applicazione. I conflitti nel rapporto sono quelli rimasti dopo l'applicazione.

La directory di stato è legata alle due radici canoniche: non riutilizzarla per altre raccolte. Le tre directory devono essere disgiunte, senza annidamenti. Raccolte e metadati sono considerati locali e fidati; una sola istanza, nessuna modifica esterna durante un comando. Nessun conflitto strutturale file/directory. Symlink e file speciali sono ignorati; una destinazione non regolare non viene sovrascritta. Un errore di scansione di una directory blocca anche i percorsi noti sottostanti, evitando cancellazioni spurie.

`metadata.json` contiene riferimenti, conflitti e scelte; `blobs/` contiene copie binarie immutabili. Il JSON è sostituito tramite rename atomico dopo la scrittura dei blob. Per semplicità i vecchi blob non vengono eliminati: lo spazio occupato può crescere anche con plan ripetuti. Non eliminare singoli blob manualmente. L'applicazione non è una transazione globale: un errore non annulla operazioni già riuscite. Per ogni percorso fallito resta il riferimento precedente; il comando successivo rivaluta lo stato effettivo. Non viene promessa durabilità contro interruzioni di alimentazione.
