open Resolver

let lit id n : expr = { id; desc = Literal n }
let ref_ id n : expr = { id; desc = Ref n }

let a : modul = {
  id = 1; name = "A"; imports = []; opens = [];
  declarations = [ { id = 2; name = "x"; exported = true; expr = lit 3 42 } ];
}

let b : modul = {
  id = 4; name = "B";
  imports = [ { id = 5; module_name = "A"; alias = "a" } ];
  opens = [];
  declarations = [
    { id = 6; name = "x"; exported = false; expr = lit 7 0 };
    { id = 8; name = "result"; exported = true;
      expr = { id = 9; desc = Let ("x", ref_ 10 (Qualified ("a", "x")),
        { id = 11; desc = Pair (ref_ 12 (Simple "x"), ref_ 13 (Qualified ("a", "x"))) }) } }
  ];
}

let c : modul = {
  id = 20; name = "C"; imports = []; opens = [];
  declarations = [ { id = 21; name = "x"; exported = true; expr = lit 22 99 } ];
}

let ambiguous_b : modul = {
  b with
  imports = b.imports @ [ { id = 23; module_name = "C"; alias = "c" } ];
  opens = [ { id = 24; alias = "a" }; { id = 25; alias = "c" } ];
  declarations = [ { id = 26; name = "result"; exported = true;
    expr = ref_ 27 (Simple "x") } ];
}

let () =
  let report = resolve [a; b] in
  (match report.linked with
   | Some [_; linked_b] ->
     (match List.nth linked_b.declarations 1 with
      | { expr = { desc = LLet (_, local, { desc = LRef (_, imported); _ },
          { desc = LPair ({ desc = LRef (_, body_local); _ }, _); _ }); _ }; _ } ->
        Printf.printf "A.x=%d, Let x=%d, riferimento locale=%d\n" imported local body_local
      | _ -> assert false)
   | _ -> failwith "risoluzione inattesa");
  let report = resolve [a; c; ambiguous_b] in
  List.iter (fun (d : diagnostic) -> match d.kind with
    | Ambiguous_name (name, modules) ->
      Printf.printf "nodo %d: %s ambiguo tra %s\n" d.node name (String.concat ", " modules)
    | _ -> Printf.printf "nodo %d: altro errore\n" d.node
  ) report.diagnostics
