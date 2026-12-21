open Recipe_json

let recipe : recipe = {
  name = "Patate al forno";
  servings = 4;
  ingredients = [
    {
      name = "Patate";
      quantity = Amount { value = 1.5; unit = "kg" };
      alternatives = ["Patate dolci"; "Topinambur"];
      note = Some "";
    };
    {
      name = "Sale";
      quantity = Text "quanto basta";
      alternatives = [];
      note = None;
    };
  ];
  steps = ["Tagliare le patate e salare."; "Cuocere in forno fino a doratura."];
}

let () =
  let serialized = Yojson.Safe.pretty_to_string (to_json recipe) in
  print_endline serialized;
  (* Il parsing del testo riproduce il passaggio attraverso un file JSON. *)
  let parsed = Yojson.Safe.from_string serialized in
  match of_json parsed with
  | Ok restored ->
      assert (restored = recipe);
      Printf.printf "Ricetta riletta: %s (%d porzioni)\n"
        restored.name restored.servings
  | Error { path; description } ->
      Printf.eprintf "%s: %s\n" path description;
      exit 1
