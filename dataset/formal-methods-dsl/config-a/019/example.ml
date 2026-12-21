open Resolver

let lit id n : expr = { id; desc = Literal n }
let ref_ id n : expr = { id; desc = Ref n }

let library : modul = {
  id = 1; name = "Library"; imports = []; opens = [];
  declarations = [{ id = 2; name = "x"; exported = true; value = lit 3 42 }];
}

let client : modul = {
  id = 10; name = "Client";
  imports = [{ id = 11; module_name = "Library"; alias = "L" }];
  opens = [{ id = 12; alias = "L" }];
  declarations = [
    { id = 13; name = "x"; exported = false; value = lit 14 1 };
    { id = 15; name = "result"; exported = true;
      value = { id = 16; desc = Let ("x", ref_ 17 (Qualified ("L", "x")),
        { id = 18; desc = Pair (ref_ 19 (Simple "x"), ref_ 20 (Qualified ("L", "x"))) }) } }
  ];
}

let show_success () =
  match (resolve [library; client]).outcome with
  | Errors _ -> print_endline "Unexpected errors"
  | Linked [_; client] ->
      (match (List.nth client.declarations 1).value.desc with
       | LLet (_, local, { desc = LRef imported; _ },
               { desc = LPair ({ desc = LRef local_ref; _ }, _); _ }) ->
           Printf.printf "Imported symbol: %d; local symbol: %d; local reference: %d\n" imported local local_ref
       | _ -> assert false)
  | Linked _ -> assert false

let show_ambiguity () =
  let other : modul = {
    id = 30; name = "Other"; imports = []; opens = [];
    declarations = [{ id = 31; name = "x"; exported = true; value = lit 32 7 }];
  } in
  let consumer : modul = {
    id = 40; name = "Consumer";
    imports = [{ id = 41; module_name = "Library"; alias = "L" };
               { id = 42; module_name = "Other"; alias = "O" }];
    opens = [{ id = 43; alias = "L" }; { id = 44; alias = "O" }];
    declarations = [{ id = 45; name = "value"; exported = false; value = ref_ 46 (Simple "x") }];
  } in
  match (resolve [library; other; consumer]).outcome with
  | Linked _ -> print_endline "Unexpected success"
  | Errors errors -> List.iter (fun (d : diagnostic) -> match d.kind with
      | Ambiguous_name (name, modules) ->
          Printf.printf "Node %d: ambiguous %s (%s)\n" d.node name (String.concat ", " modules)
      | _ -> Printf.printf "Node %d: another error\n" d.node) errors

let () = show_success (); show_ambiguity ()
