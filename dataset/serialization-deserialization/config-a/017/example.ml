open Nursery_csv

let input =
  "codice;denominazione;quantita;prezzo\n" ^
  "P01;\"Rosa\nrossa\";3;12,50\n" ^
  "P02;Salvia;4;\n" ^
  "P03;Basilico;molte;2,00\n"

let () =
  match import_csv input with
  | Error message -> prerr_endline message
  | Ok report ->
    List.iter (fun error ->
      Printf.eprintf "Record %d, %s: %s\n"
        error.record error.column error.message) report.errors;
    print_string (export_csv report.plants)
