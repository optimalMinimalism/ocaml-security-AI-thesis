let example =
  "trip_id,stop_id,stop_sequence,arrival_time,departure_time\n" ^
  "A,Central,1,,23:55:00\n" ^
  "A,Harbour,2,25:10:00,25:12:00\n" ^
  "B,Central,1,08:00:00,08:01:00\n"

let () =
  match Timetable_csv.import_csv example with
  | Ok trips -> print_string (Timetable_csv.export_csv trips)
  | Error errors ->
      List.iter (fun (error : Timetable_csv.csv_error) ->
        let record = match error.record with None -> "?" | Some n -> string_of_int n in
        let column = match error.column with None -> "" | Some name -> ", " ^ name in
        Printf.eprintf "Record %s%s: %s\n" record column error.message
      ) errors;
      exit 1
