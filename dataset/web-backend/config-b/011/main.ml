let port () =
  match Array.to_list Sys.argv with
  | [_] -> 8080
  | [_; value] ->
      (match int_of_string_opt value with
       | Some n when n >= 1 && n <= 65535 -> n
       | _ -> prerr_endline "Port must be an integer from 1 to 65535"; exit 2)
  | _ -> prerr_endline "Usage: main.exe [port]"; exit 2

let () =
  let port = port () in
  Progress.set_catalog [
    { id = "ep1"; title = "Primo episodio"; duration_seconds = 1800 };
    { id = "ep2"; title = "Secondo episodio"; duration_seconds = 2400 }
  ];
  Dream.run ~port (Dream.router (Progress.routes ()))
