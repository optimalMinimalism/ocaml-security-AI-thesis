open Recipe_json

let original : recipe = {
  name = "Patate al forno";
  servings = 4;
  ingredients = [
    {
      name = "Patate";
      quantity = Amount { value = 1.5; unit_ = "kg" };
      alternatives = ["Patate dolci"; "Topinambur"];
      note = None;
    };
    {
      name = "Sale";
      quantity = Text "quanto basta";
      alternatives = [];
      note = Some "";
    };
  ];
  steps = [
    "Tagliare le patate e disporle in una teglia.";
    "Salare e cuocere in forno a 200 °C per 40 minuti.";
  ];
}

let () =
  let serialized = Yojson.Safe.pretty_to_string (to_json original) in
  print_endline serialized;
  (* Lo stesso parser può leggere un file tramite Yojson.Safe.from_file. *)
  let parsed = Yojson.Safe.from_string serialized in
  match of_json parsed with
  | Error { path; description } ->
      Printf.eprintf "%s: %s\n" path description;
      exit 1
  | Ok restored ->
      if restored <> original then begin
        prerr_endline "La ricetta riletta differisce dall'originale";
        exit 1
      end;
      Printf.printf "\nRicetta riletta: %s (%d porzioni)\n"
        restored.name restored.servings
