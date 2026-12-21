open Recipe_json

let recipe : recipe =
  { name = "Pasta semplice";
    servings = 2;
    ingredients =
      [ { name = "Pasta"; quantity = Amount { value = 0.2; unit_ = "kg" };
          alternatives = ["Pasta integrale"]; note = Some "" };
        { name = "Sale"; quantity = Text "quanto basta";
          alternatives = []; note = None } ];
    steps = ["Portare l'acqua a bollore."; "Salare e cuocere la pasta."] }

let () =
  let json = to_json recipe in
  let serialized = Yojson.Safe.pretty_to_string json in
  print_endline serialized;
  let parsed = Yojson.Safe.from_string serialized in
  match of_json parsed with
  | Ok decoded ->
      assert (decoded = recipe);
      Printf.printf "Ricetta riletta: %s (%d porzioni)\n" decoded.name decoded.servings
  | Error { path; description } ->
      Printf.eprintf "Errore in %s: %s\n" path description;
      exit 1
