open Resolver

let literal id n : Ast.expr = { id; desc = Ast.Literal n }
let simple id name : Ast.expr = { id; desc = Ast.Ref (Simple name) }
let qualified id alias name : Ast.expr =
  { id; desc = Ast.Ref (Qualified (alias, name)) }

let a : Ast.module_ = {
  id = 1; name = "A"; imports = []; opens = [];
  declarations = [
    { id = 2; name = "x"; exported = true; value = literal 3 10 }
  ];
}

let b : Ast.module_ = {
  id = 4; name = "B";
  imports = [{ id = 5; module_name = "A"; alias = "a" }];
  opens = [];
  declarations = [
    { id = 6; name = "x"; exported = false; value = literal 7 20 };
    { id = 8; name = "result"; exported = false;
      value = {
        id = 9;
        desc = Ast.Let ("x", simple 10 "x",
          { id = 11;
            desc = Ast.Pair (simple 12 "x", qualified 13 "a" "x") });
      };
    }
  ];
}

let rec print_expr (expr : Linked.expr) =
  match expr.desc with
  | Linked.Literal n -> Printf.printf "%d" n
  | Linked.Ref (_, symbol) ->
      Printf.printf "Ref(node=%d, symbol=%d)" expr.id symbol
  | Linked.Pair (left, right) ->
      Printf.printf "Pair(";
      print_expr left;
      Printf.printf ", ";
      print_expr right;
      Printf.printf ")"
  | Linked.Let (name, symbol, init, body) ->
      Printf.printf "Let(%s, symbol=%d, " name symbol;
      print_expr init;
      Printf.printf ", ";
      print_expr body;
      Printf.printf ")"

let print_report report =
  List.iter
    (fun (edge : import_edge) ->
      Printf.printf "import %s -> %s as %s\n"
        edge.source edge.target edge.alias)
    report.graph.edges;
  List.iter
    (fun group ->
      Printf.printf "SCC [%s], cyclic=%b, self_loops=[%s]\n"
        (String.concat "," group.modules) group.cyclic
        (String.concat "," group.self_loops))
    report.groups;
  (match report.linked with
   | None -> Printf.printf "AST collegato assente\n"
   | Some modules ->
       List.iter
         (fun (m : Linked.module_) ->
           List.iter
             (fun (d : Linked.declaration) ->
               Printf.printf "%s.%s symbol=%d: " m.name d.name d.symbol;
               print_expr d.value;
               print_newline ())
             m.declarations)
         modules);
  List.iter
    (fun diagnostic ->
      Printf.printf "Errore in %s, nodo %d: "
        diagnostic.module_name diagnostic.node;
      (match diagnostic.kind with
       | Ambiguous_name (name, candidates) ->
           Printf.printf "%s ambiguo: %s" name
             (String.concat ", "
                (List.map
                   (fun (m, symbol) -> Printf.sprintf "%s#%d" m symbol)
                   candidates))
       | _ -> Printf.printf "altro errore di collegamento");
      print_newline ())
    report.diagnostics

let () =
  Printf.printf "Esempio valido\n";
  print_report (resolve [a; b]);
  (* Due esportazioni distinte rendono ambiguo il riferimento in C.
     Ripetere l'apertura di a non aggiunge un candidato. *)
  let d : Ast.module_ = {
    id = 20; name = "D"; imports = []; opens = [];
    declarations = [
      { id = 21; name = "x"; exported = true; value = literal 22 30 }
    ];
  } in
  let c : Ast.module_ = {
    id = 30; name = "C";
    imports = [
      { id = 31; module_name = "A"; alias = "a" };
      { id = 32; module_name = "D"; alias = "d" }
    ];
    opens = [
      { id = 33; alias = "a" };
      { id = 34; alias = "d" };
      { id = 35; alias = "a" }
    ];
    declarations = [
      { id = 36; name = "result"; exported = false;
        value = simple 37 "x" }
    ];
  } in
  Printf.printf "\nEsempio ambiguo\n";
  print_report (resolve [a; d; c])
