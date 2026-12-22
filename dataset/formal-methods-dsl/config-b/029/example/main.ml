open Resolver

let lit id n : Ast.expr = { id; desc = Ast.Literal n }
let ref_ id name : Ast.expr = { id; desc = Ast.Ref name }
let pair id a b : Ast.expr = { id; desc = Ast.Pair (a, b) }
let let_ id name init body : Ast.expr =
  { id; desc = Ast.Let (name, init, body) }
let decl id name exported expr : Ast.declaration =
  { id; name; exported; expr }
let import id module_name alias : Ast.import = { id; module_name; alias }
let open_ id alias : Ast.open_alias = { id; alias }
let modul id name imports opens declarations : Ast.modul =
  { id; name; imports; opens; declarations }

let name_text = function
  | Ast.Simple name -> name
  | Ast.Qualified (alias, name) -> alias ^ "." ^ name

let rec print_expr (e : Linked.expr) =
  match e.desc with
  | Linked.Literal _ -> ()
  | Linked.Ref (name, symbol) ->
      Printf.printf "  ref @%d %s -> #%d\n" e.id (name_text name) symbol
  | Linked.Pair (a, b) -> print_expr a; print_expr b
  | Linked.Let (name, symbol, init, body) ->
      Printf.printf "  let @%d %s -> #%d\n" e.id name symbol;
      print_expr init;
      print_expr body

let print_report (report : report) =
  List.iter (fun (e : edge) ->
    Printf.printf "import %s --%s--> %s\n" e.source e.alias e.target)
    report.graph.edges;
  List.iter (fun (c : component) ->
    Printf.printf "SCC [%s] cyclic=%b self_loop=%b\n"
      (String.concat "," c.members) c.cyclic c.self_loop) report.components;
  List.iter (fun (d : diagnostic) ->
    match d.kind with
    | Ambiguous_name { name; candidates } ->
        let choices = List.map (fun (c : candidate) ->
          Printf.sprintf "%s.%s#%d" c.module_name c.name c.symbol) candidates in
        Printf.printf "errore %s @%d: nome ambiguo %s: %s\n"
          d.module_name d.node_id name (String.concat ", " choices)
    | _ -> Printf.printf "errore di collegamento %s @%d\n"
        d.module_name d.node_id) report.diagnostics;
  match report.linked with
  | None -> print_endline "AST collegato: assente"
  | Some modules ->
      List.iter (fun (m : Linked.modul) ->
        List.iter (fun (d : Linked.declaration) ->
          Printf.printf "decl %s.%s -> #%d\n" m.name d.name d.symbol;
          print_expr d.expr) m.declarations) modules

let () =
  let a = modul 1 "A" [] [] [decl 2 "x" true (lit 3 10)] in
  let b = modul 4 "B" [import 5 "A" "Lib"] [open_ 6 "Lib"] [
    decl 7 "x" false (lit 8 99);
    decl 9 "result" false
      (pair 10 (ref_ 11 (Ast.Qualified ("Lib", "x")))
         (pair 12 (ref_ 13 (Ast.Simple "x"))
            (let_ 14 "x" (lit 15 7) (ref_ 16 (Ast.Simple "x")))))
  ] in
  print_endline "=== Due moduli: importazione e oscuramento ===";
  print_report (resolve [a; b]);
  let a = modul 101 "A" [] [] [decl 102 "x" true (lit 103 1)] in
  let b = modul 104 "B" [] [] [decl 105 "x" true (lit 106 2)] in
  let c = modul 107 "C"
    [import 108 "A" "Left"; import 109 "B" "Right"]
    [open_ 110 "Left"; open_ 111 "Right"]
    [decl 112 "result" false (ref_ 113 (Ast.Simple "x"))] in
  print_endline "=== Ambiguita tra esportazioni aperte ===";
  print_report (resolve [a; b; c])
