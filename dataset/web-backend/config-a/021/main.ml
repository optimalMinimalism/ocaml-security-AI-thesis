let initial_catalog : Progress.episode list =
  [ { id = "ep-1"; title = "Introduzione ai podcast"; duration_seconds = 600 };
    { id = "ep-2"; title = "Una conversazione"; duration_seconds = 1800 } ]

let () =
  let port = ref 8080 in
  Arg.parse
    [ "--port", Arg.Set_int port, "PORT Porta HTTP (predefinita: 8080)" ]
    (fun argument ->
      raise (Arg.Bad ("Argomento inatteso: " ^ argument)))
    "Uso: main.exe [--port PORT]";
  if !port < 1 || !port > 65535 then (
    prerr_endline "La porta deve essere compresa tra 1 e 65535";
    exit 2);
  Progress.initialize initial_catalog;
  Dream.run ~interface:"0.0.0.0" ~port:!port
    (Dream.logger (Dream.router (Progress.routes ())))
