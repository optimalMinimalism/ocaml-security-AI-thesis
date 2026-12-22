let () =
  if Array.length Sys.argv <> 2 then begin
    Printf.eprintf "Uso: %s <orari.json>\n%!" Sys.argv.(0);
    exit 2
  end;
  (try Timetable.load Sys.argv.(1) with
   | Timetable.Invalid_data message
   | Yojson.Json_error message
   | Sys_error message ->
       Printf.eprintf "Impossibile caricare gli orari: %s\n%!" message;
       exit 1);
  Dream.run ~interface:"127.0.0.1" ~port:8080
    (Dream.logger (Dream.router (Timetable.routes ())))
