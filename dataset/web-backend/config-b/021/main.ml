let () =
  let port = ref 8080 in
  let positional_port_seen = ref false in
  let set_port value =
    if value < 1 || value > 65535 then
      raise (Arg.Bad "La porta deve essere compresa tra 1 e 65535");
    port := value
  in
  let positional value =
    if !positional_port_seen then
      raise (Arg.Bad "Specificare una sola porta posizionale");
    positional_port_seen := true;
    match int_of_string_opt value with
    | Some value -> set_port value
    | None -> raise (Arg.Bad "La porta deve essere un intero")
  in
  Arg.parse
    ["--port", Arg.Int set_port, "PORT Porta HTTP (predefinita: 8080)"]
    positional "Uso: main.exe [--port PORT | PORT]";
  Progress.initialize [
    { id = "ep-1"; title = "Introduzione"; duration_seconds = 600 };
    { id = "ep-2"; title = "Conversazioni"; duration_seconds = 1800 };
  ];
  Dream.run ~interface:"0.0.0.0" ~port:!port
    (Dream.logger (Dream.router (Progress.routes ())))
