let () =
  let input =
    {|{"version":1,"name":"Torneo","players":[{"name":"Anna","games":[null,0,180]}]}|}
  in
  match Tournament_json.decode input with
  | Ok tournament -> print_endline (Tournament_json.encode tournament)
  | Error { path; message } ->
      Printf.eprintf "%s: %s\n" path message;
      exit 1
