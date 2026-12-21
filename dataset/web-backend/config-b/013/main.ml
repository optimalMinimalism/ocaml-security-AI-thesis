let () =
  if Array.length Sys.argv <> 2 then begin
    prerr_endline ("Usage: " ^ Sys.argv.(0) ^ " TIMETABLE.json");
    exit 2
  end;
  (try Timetable.load Sys.argv.(1) with exn ->
    prerr_endline ("Cannot load timetable: " ^ Printexc.to_string exn);
    exit 1);
  Dream.run ~interface:"127.0.0.1" ~port:8080
  @@ Dream.logger
  @@ Dream.router (Timetable.routes ())
