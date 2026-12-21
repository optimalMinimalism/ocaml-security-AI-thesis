open Recipe_json

let recipe : recipe =
  { name = "Pasta";
    servings = 2;
    ingredients =
      [ { name = "Pasta"; quantity = Amount { value = 0.2; unit_ = "kg" };
          alternatives = [ "Pasta integrale" ]; note = Some "" };
        { name = "Sale"; quantity = Text "quanto basta";
          alternatives = []; note = None } ];
    steps = [ "Cuocere la pasta"; "Aggiungere il sale" ] }

let () =
  let encoded = Yojson.Safe.to_string (to_json recipe) in
  print_endline encoded;
  let json = Yojson.Safe.from_string encoded in
  match of_json json with
  | Ok decoded -> Printf.printf "Ricetta riletta: %s (%d porzioni)\n" decoded.name decoded.servings
  | Error { path; description } ->
      Printf.eprintf "Errore in %s: %s\n" path description;
      exit 1
