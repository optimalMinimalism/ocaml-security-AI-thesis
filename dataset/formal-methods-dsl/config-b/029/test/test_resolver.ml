open Resolver

let next = ref 0
let id () = incr next; !next
let lit n : Ast.expr = { id = id (); desc = Ast.Literal n }
let ref_ name : Ast.expr = { id = id (); desc = Ast.Ref name }
let simple name = ref_ (Ast.Simple name)
let qualified alias name = ref_ (Ast.Qualified (alias, name))
let pair a b : Ast.expr = { id = id (); desc = Ast.Pair (a, b) }
let let_ name init body : Ast.expr =
  { id = id (); desc = Ast.Let (name, init, body) }
let decl ?(exported = false) name expr : Ast.declaration =
  { id = id (); name; exported; expr }
let import module_name alias : Ast.import = { id = id (); module_name; alias }
let open_ alias : Ast.open_alias = { id = id (); alias }
let modul ?(imports = []) ?(opens = []) name declarations : Ast.modul =
  { id = id (); name; imports; opens; declarations }
let successful report =
  assert (report.diagnostics = []);
  Option.get report.linked
let has predicate report =
  List.exists (fun (d : diagnostic) -> predicate d.kind) report.diagnostics
let reference (e : Linked.expr) =
  match e.desc with Linked.Ref (_, symbol) -> symbol | _ -> assert false

let () =
  (* Forward visibility, nonrecursive Let, nested shadowing. *)
  let expr = let_ "x" (simple "x")
      (let_ "x" (simple "x") (simple "x")) in
  let m = modul "M" [decl "result" expr; decl "x" (lit 9)] in
  let report = resolve [m] in
  assert (report = resolve [m]);
  let m = List.hd (successful report) in
  let result = List.hd m.declarations in
  let global = List.nth m.declarations 1 in
  (match result.expr.desc with
   | Linked.Let (_, outer, init, body) ->
       assert (reference init = global.symbol);
       (match body.desc with
        | Linked.Let (_, inner, init, body) ->
            assert (reference init = outer);
            assert (reference body = inner);
            assert (inner <> outer && outer <> global.symbol)
        | _ -> assert false)
   | _ -> assert false);
  let a = modul "A" [decl ~exported:true "x" (lit 1); decl "private" (lit 2)] in
  (* Repeated opens and aliases of the same symbol do not multiply candidates. *)
  let b = modul "B" ~imports:[import "A" "a"; import "A" "again"]
      ~opens:[open_ "a"; open_ "a"; open_ "again"]
      [decl "value" (simple "x")] in
  ignore (successful (resolve [a; b]));
  let b = modul "B" ~imports:[import "A" "a"] [
      decl "v" (pair (qualified "a" "private") (qualified "a" "missing"))] in
  let r = resolve [a; b] in
  assert (r.linked = None && List.length r.diagnostics = 2);
  assert (has (function Non_exported_member _ -> true | _ -> false) r);
  assert (has (function Unknown_member _ -> true | _ -> false) r);
  let b = modul "B" [decl ~exported:true "x" (lit 2)] in
  let c = modul "C" ~imports:[import "A" "a"; import "B" "b"]
      ~opens:[open_ "a"; open_ "b"; open_ "a"] [decl "v" (simple "x")] in
  let r = resolve [a; b; c] in
  assert (has (function
    | Ambiguous_name { candidates; _ } -> List.length candidates = 2
    | _ -> false) r);
  (* Local globals take precedence over both open exporters. *)
  let c = { c with Ast.declarations = [decl "v" (simple "x"); decl "x" (lit 3)] } in
  ignore (successful (resolve [a; b; c]));
  let broken = modul "Broken"
      ~imports:[import "Missing" "a"; import "A" "a"]
      ~opens:[open_ "unknown"]
      [decl "x" (simple "missing"); decl "x" (qualified "unknown" "x")] in
  let r = resolve [a; broken] in
  assert (r.linked = None && List.length r.diagnostics = 6);
  assert (has (function Duplicate_global _ -> true | _ -> false) r);
  assert (has (function Duplicate_import_alias _ -> true | _ -> false) r);
  assert (has (function Unknown_import_module _ -> true | _ -> false) r);
  assert (has (function Unknown_open_alias _ -> true | _ -> false) r);
  assert (has (function Unresolved_name _ -> true | _ -> false) r);
  assert (has (function Unknown_import_alias _ -> true | _ -> false) r);
  assert (List.exists (fun (e : edge) -> not e.target_exists) r.graph.edges);
  (* Mutual references and self-imports are legal, irrespective of exports
     used by other modules. All imported references below are exported. *)
  let a = modul "A" ~imports:[import "B" "b"; import "A" "self"]
      [decl ~exported:true "x" (qualified "b" "y")] in
  let b = modul "B" ~imports:[import "A" "a"]
      [decl ~exported:true "y" (qualified "a" "x")] in
  let r = resolve [a; b] in
  ignore (successful r);
  assert (r.components = [{ members = ["A"; "B"]; cyclic = true; self_loop = true }]);
  let self = modul "Self" ~imports:[import "Self" "s"] [] in
  let r = resolve [self] in
  ignore (successful r);
  assert (r.components = [{ members = ["Self"]; cyclic = true; self_loop = true }]);
  assert ((resolve []).components = []);
  ignore (successful (resolve []));
  print_endline "Tutti i test superati."
