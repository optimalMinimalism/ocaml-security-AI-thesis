# Line_index

Requisiti: OCaml 5.x, Dune >= 3.0. Librerie: Stdlib, Unix (incluse in OCaml) e Yojson.Basic (pacchetto opam `yojson`).

```sh
opam install 'ocaml>=5.0.0' 'dune>=3.0' yojson
dune build
printf 'prima\nseconda\nterza\nquarta' > esempio.txt
dune exec ./main.exe -- esempio.txt esempio.index.json
```

Output:

```text
Totale righe: 4
Indice utilizzabile
2: seconda
3: terza
4: quarta
```

Il programma costruisce l'indice, lo riapre e legge tre righe dalla seconda. Per richieste successive basta usare `open_index` e `read_lines`, senza ricostruire l'indice. Il totale è disponibile tramite `total_lines`.

L'indice JSON contiene versione, dimensione in byte, mtime e posizioni int64 rappresentate come stringhe decimali. La costruzione usa un buffer di 64 KiB; conserva in memoria solo le posizioni delle righe. Le letture usano seek binario e non ripercorrono il testo precedente.

La scrittura usa un file temporaneo nella directory dell'indice e una rinomina atomica. Il file sorgente deve essere regolare. Gli indici devono essere prodotti da questo modulo e non modificati manualmente: all'apertura viene validata la struttura, non riletta l'intera sorgente.

La rilevazione delle modifiche usa dimensione e mtime, come richiesto: modifiche che preservano entrambi non sono rilevabili in modo affidabile. I controlli prima e dopo le operazioni non sostituiscono il coordinamento con eventuali scrittori concorrenti. Lo stato esposto è quello dell'apertura; `read_lines` controlla nuovamente il file e rifiuta indici già marcati come modificati.
