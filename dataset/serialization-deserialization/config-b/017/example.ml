open Nursery_csv

let () =
  let input =
    "codice;denominazione;quantita;prezzo\n" ^
    "P01;\"Rosa\nrossa\";3;12,50\n" ^
    "P02;Menta;2;\n" ^
    "P03;Salvia;molte;4,00\n"
  in
  match import_csv input with
  | Error message -> Printf.eprintf "Errore CSV: %s\n" message
  | Ok report ->
      List.iter (fun e ->
        Printf.eprintf "Record %d, colonna %s: %s\n" e.record e.colonna e.messaggio
      ) report.errori;
      print_string (export_csv report.piante)
