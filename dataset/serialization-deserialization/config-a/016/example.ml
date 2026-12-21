let () =
  let input =
    {|{"version":1,"name":"Torneo","players":[{"name":"Anna","games":[null,0,180]}]}|}
  in
  match Tournament_json.decode input with
  | Ok tournament -> print_endline (Tournament_json.encode tournament)
  | Error error ->
      Printf.eprintf "%s: %s\n" error.path error.message;
      exit 1
