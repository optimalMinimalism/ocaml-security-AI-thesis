# Esempio minimo

Richiede OCaml 5.x, Dune >= 3.0 e Yojson. Le librerie utilizzate sono Stdlib (inclusa in OCaml), Unix (inclusa nella distribuzione OCaml) e Yojson.Basic (pacchetto `yojson`).

```sh
opam install 'ocaml>=5.0' 'dune>=3.0' yojson
dune build
printf 'prima\nseconda\nterza\nquarta\nquinta' > esempio.txt
dune exec ./main.exe -- esempio.txt esempio.index.json
```

Output:

```text
Indice salvato: 5 righe
Stato: utilizzabile
2: seconda
3: terza
4: quarta
```

`main.ml` costruisce l'indice, lo riapre e legge tre righe dalla seconda posizione. Nelle richieste successive basta chiamare `open_index`, quindi `read_lines`: il testo viene letto direttamente dalla posizione indicizzata. Un file vuoto ha zero righe; LF finale non aggiunge una riga; CR viene conservato.

Gli offset e la dimensione sono serializzati come stringhe decimali int64 per evitare perdite di precisione JSON. La costruzione legge blocchi di 64 KiB e conserva in memoria soltanto gli offset e i dati dell'indice; memoria e dimensione dell'indice crescono con il numero di righe. La scrittura dell'indice usa un file temporaneo nella stessa directory e una rinomina.

Lo stato restituito da `status` fotografa il momento di apertura. `read_lines` controlla nuovamente dimensione e mtime e restituisce `Error Modified_file` se rileva una modifica. File assenti o inaccessibili producono `Io_error`. Il rilevamento non distingue modifiche che preservano dimensione e mtime; evitare scritture concorrenti durante costruzione e lettura. Gli indici devono essere prodotti da questo modulo e mantenuti integri: la validazione strutturale non verifica ogni offset contro il testo originale.
