open Timetable_csv

let example =
  "trip_id,stop_id,stop_sequence,arrival_time,departure_time\n\
   B,Terminal,2,25:10:00,25:11:00\n\
   A,\"Piazza, centro\",1,,08:00:00\n\
   B,Stazione,1,24:50:00,24:51:00\n\
   A,\"Fermata \"\"Museo\"\"\",2,08:10:00,08:11:00\n"

let () =
  match import_csv example with
  | Error errors ->
      List.iter (fun error ->
        Printf.eprintf "Record %d%s: %s\n"
          error.record
          (match error.column with None -> "" | Some c -> ", colonna " ^ c)
          error.message
      ) errors;
      exit 1
  | Ok trips ->
      let csv = export_csv trips in
      (* Verifica anche il round trip e la stabilità dell'esportazione. *)
      (match import_csv csv with
       | Ok reconstructed when reconstructed = trips -> ()
       | _ -> failwith "Round trip fallito");
      (match import_csv csv with
       | Ok reconstructed when export_csv reconstructed = csv -> ()
       | _ -> failwith "Esportazione non stabile");
      print_string csv
