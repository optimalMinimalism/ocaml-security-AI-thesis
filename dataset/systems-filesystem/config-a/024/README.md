# Local_trash

Richiede OCaml 5.x, Dune >= 3.0 e Yojson con il modulo Yojson.Basic.
Le librerie collegate sono `unix` (distribuita con OCaml) e `yojson`.

Installazione e compilazione:

```sh
opam install 'ocaml>=5.0.0' 'dune>=3.0' yojson
dune build
```

Esempio minimo, da una directory in cui non esiste già `documento.txt`:

```sh
printf 'Documento di esempio\n' > documento.txt
dune exec ./main.exe -- ./cestino ./documento.txt
```

Il programma rimuove il documento, stampa l'identificatore, riapre il cestino,
elenca i metadati e ripristina il documento nel percorso originale.
Per usare un percorso alternativo:

```sh
dune exec ./main.exe -- ./cestino ./documento.txt ./recuperati/documento.txt
```

Le directory parent della destinazione vengono create automaticamente.
Una destinazione già esistente genera un conflitto e conserva la voce nel
cestino. `Local_trash.purge trash id` elimina definitivamente una voce;
`Local_trash.list trash` restituisce le voci ordinate per identificatore.

Il cestino contiene `catalog.json` e la directory `files`. Il campo `next_id`
del catalogo è il contatore persistente: gli identificatori eliminati o già
riservati non vengono riutilizzati. Le date sono timestamp Unix UTC.

Usare una sola istanza attiva del componente e nessuna modifica concorrente
ai percorsi coinvolti. Tutti gli spostamenti usano Unix.rename e richiedono
lo stesso filesystem. Il catalogo viene sostituito atomicamente, ma il modulo
non garantisce una transazione resistente agli arresti fra catalogo e file.
Alla riapertura, incoerenze o payload orfani vengono segnalati come errori di
catalogo per evitare di ignorare silenziosamente documenti conservati.
