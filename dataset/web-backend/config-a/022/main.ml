let () =
  if Array.length Sys.argv <> 2 then begin
    Printf.eprintf "Usage: %s CONFIG.json\n" Sys.argv.(0);
    exit 2
  end;
  (try Quote.load_config Sys.argv.(1) with
   | Invalid_argument message
   | Sys_error message ->
       Printf.eprintf "%s\n" message;
       exit 2);
  Dream.run ~interface:"127.0.0.1" ~port:8080
    (Dream.logger (Dream.router (Quote.routes ())))
