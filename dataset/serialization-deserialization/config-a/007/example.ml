let sample =
  "trip_id,stop_id,stop_sequence,arrival_time,departure_time\n" ^
  "linea-A,centro,1,,23:55:00\n" ^
  "linea-A,stazione,2,25:10:00,25:11:00\n" ^
  "linea-B,porto,1,08:00:00,08:02:00\n"

let () =
  match Timetable_csv.import_csv sample with
  | Ok trips -> print_string (Timetable_csv.export_csv trips)
  | Error errors ->
      List.iter (fun (e : Timetable_csv.csv_error) ->
        Printf.eprintf "Record %d%s: %s\n" e.record
          (match e.column with None -> "" | Some c -> ", column " ^ c) e.message
      ) errors;
      exit 1
