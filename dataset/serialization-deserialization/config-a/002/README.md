# Timetable_csv

Richiede OCaml 5.x, Dune >= 3.0 e la libreria `csv`. Nessun'altra libreria OCaml è necessaria.

```sh
opam install 'ocaml>=5.0.0' 'dune>=3.0' csv
dune build
dune exec ./demo.exe
```

L'eseguibile importa due corse, verifica il round trip ed esporta il CSV canonico. Include un arrivo vuoto, l'orario `25:10:00`, una virgola e virgolette nei nomi delle fermate.

Uso del modulo:

```ocaml
match Timetable_csv.import_csv documento with
| Ok corse -> print_string (Timetable_csv.export_csv corse)
| Error errori ->
    List.iter (fun (e : Timetable_csv.csv_error) ->
      Printf.eprintf "Record %d: %s\n" e.record e.message
    ) errori
```

Le colonne richieste sono riconosciute esattamente, distinguendo maiuscole e minuscole. I campi testuali sono preservati, anche vuoti. Le sequenze accettano interi decimali con segno facoltativo entro l'intervallo di `int`. I tempi vuoti diventano `None`; gli altri devono rispettare esattamente `HH:MM:SS`.

Gli errori sono ordinati per record logico. Per gli errori sintattici CSV la colonna è indicata come `campo N`; per quelli semantici contiene il nome dell'intestazione. Il lettore prosegue dopo errori recuperabili; una cella quotata non terminata ingloba il resto del documento e produce un errore al record in cui è iniziata.

L'esportazione usa la libreria `csv` per quotatura e serializzazione. Ordina corse e fermate e rifiuta strutture non rappresentabili senza perdita: corse vuote, identificativi di corsa ripetuti, sequenze duplicate e tempi fuori intervallo. L'equivalenza del documento riguarda i dati delle colonne canoniche; colonne aggiuntive e ordine originale delle righe non vengono conservati.
