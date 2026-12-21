open Timetable_csv

let example =
  "stop_id,departure_time,trip_id,stop_sequence,arrival_time,note\r\n\
   Centro,08:00:00,B,1,07:59:00,ignorata\r\n\
   Capolinea,25:10:00,A,2,25:09:00,ignorata\r\n\
   \"Stazione, \"\"Nord\"\"\",24:55:00,A,1,,ignorata\r\n"

let () =
  match import_csv example with
  | Error errors ->
      List.iter (fun e ->
        Printf.eprintf "Record %d%s: %s\n" e.record
          (match e.column with None -> "" | Some c -> ", colonna " ^ c)
          e.message) errors;
      exit 1
  | Ok trips ->
      let output = export_csv trips in
      (match import_csv output with
       | Ok restored when restored = trips -> ()
       | _ -> failwith "Round trip CSV fallito");
      print_string output
