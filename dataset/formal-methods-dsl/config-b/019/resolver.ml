type node_id = int
type symbol_id = int

type name = Simple of string | Qualified of string * string

type expr = { id : node_id; desc : expr_desc }
and expr_desc =
  | Literal of int
  | Ref of name
  | Pair of expr * expr
  | Let of string * expr * expr

type declaration = {
  id : node_id;
  name : string;
  exported : bool;
  expr : expr;
}

type import = { id : node_id; module_name : string; alias : string }
type open_alias = { id : node_id; alias : string }
type modul = {
  id : node_id;
  name : string;
  imports : import list;
  opens : open_alias list;
  declarations : declaration list;
}

type linked_expr = { id : node_id; desc : linked_expr_desc }
and linked_expr_desc =
  | LLiteral of int
  | LRef of name * symbol_id
  | LPair of linked_expr * linked_expr
  | LLet of string * symbol_id * linked_expr * linked_expr

type linked_declaration = {
  id : node_id;
  name : string;
  exported : bool;
  symbol : symbol_id;
  expr : linked_expr;
}

type linked_module = {
  id : node_id;
  name : string;
  imports : import list;
  opens : open_alias list;
  declarations : linked_declaration list;
}

type diagnostic_kind =
  | Duplicate_module of string
  | Duplicate_declaration of string
  | Duplicate_alias of string
  | Unknown_module of string
  | Unknown_open_alias of string
  | Unknown_import_alias of string
  | Unresolved_name of string
  | Not_exported of string * string
  | Ambiguous_name of string * string list

type diagnostic = { node : node_id; kind : diagnostic_kind }
type edge = { source : string; target : string; alias : string; node : node_id }
type component = { modules : string list; self_loop : bool; cyclic : bool }
type report = {
  diagnostics : diagnostic list;
  linked : linked_module list option;
  graph : edge list;
  components : component list;
}

type global = { symbol : symbol_id; exported : bool }
type module_info = { globals : (string, global) Hashtbl.t }

let resolve (modules : modul list) =
  let errors = ref [] in
  let error node kind = errors := { node; kind } :: !errors in
  let next = ref 0 in
  let fresh () = let x = !next in incr next; x in
  let infos = Hashtbl.create 16 in
  let symbols = Hashtbl.create 32 in
  (* Allocate even for invalid duplicate declarations, keeping IDs stable. *)
  List.iter (fun (m : modul) ->
    let info = { globals = Hashtbl.create 16 } in
    if Hashtbl.mem infos m.name then error m.id (Duplicate_module m.name)
    else Hashtbl.add infos m.name info;
    List.iter (fun (d : declaration) ->
      let symbol = fresh () in
      Hashtbl.replace symbols d.id symbol;
      if Hashtbl.mem info.globals d.name then
        error d.id (Duplicate_declaration d.name)
      else Hashtbl.add info.globals d.name { symbol; exported = d.exported }
    ) m.declarations
  ) modules;
  let graph = List.concat_map (fun (m : modul) ->
    List.map (fun (i : import) ->
      { source = m.name; target = i.module_name; alias = i.alias; node = i.id }
    ) m.imports
  ) modules in
  (* Kosaraju over existing module names. Traversal and output are normalized
     using input order, never hash-table iteration order. *)
  let names = List.fold_left (fun acc (m : modul) ->
    if List.mem m.name acc then acc else acc @ [m.name]
  ) [] modules in
  let neighbors name reverse =
    List.filter_map (fun (e : edge) ->
      let a, b = if reverse then e.target, e.source else e.source, e.target in
      if a = name && Hashtbl.mem infos b then Some b else None
    ) graph
  in
  let seen = Hashtbl.create 16 and order = ref [] in
  let rec visit n =
    if not (Hashtbl.mem seen n) then begin
      Hashtbl.add seen n ();
      List.iter visit (neighbors n false);
      order := n :: !order
    end
  in
  List.iter visit names;
  Hashtbl.clear seen;
  let rec collect acc n =
    if Hashtbl.mem seen n then acc else begin
      Hashtbl.add seen n ();
      List.fold_left collect (n :: acc) (neighbors n true)
    end
  in
  let groups = List.filter_map (fun n ->
    if Hashtbl.mem seen n then None else Some (collect [] n)
  ) !order in
  let components = List.filter_map (fun n ->
    match List.find_opt (List.mem n) groups with
    | None -> None
    | Some group ->
      let ordered = List.filter (fun x -> List.mem x group) names in
      if List.hd ordered <> n then None else
      let self_loop = List.exists (fun (e : edge) ->
        e.source = e.target && List.mem e.source group
      ) graph in
      Some { modules = ordered; self_loop; cyclic = self_loop || List.length ordered > 1 }
  ) names in
  let linked_modules = List.map (fun (m : modul) ->
    let info = Hashtbl.find infos m.name in
    let aliases = Hashtbl.create 16 in
    List.iter (fun (i : import) ->
      if Hashtbl.mem aliases i.alias then error i.id (Duplicate_alias i.alias)
      else Hashtbl.add aliases i.alias i.module_name;
      if not (Hashtbl.mem infos i.module_name) then error i.id (Unknown_module i.module_name)
    ) m.imports;
    let opened = ref [] in
    List.iter (fun (o : open_alias) ->
      if not (Hashtbl.mem aliases o.alias) then error o.id (Unknown_open_alias o.alias)
      else if not (List.mem o.alias !opened) then opened := !opened @ [o.alias]
    ) m.opens;
    let rec lexical name = function
      | [] -> None
      | (n, s) :: rest -> if n = name then Some s else lexical name rest
    in
    let resolve_ref node scopes = function
      | Simple name ->
        (match lexical name scopes with
         | Some s -> Some s
         | None ->
           match Hashtbl.find_opt info.globals name with
           | Some g -> Some g.symbol
           | None ->
             let candidates = List.fold_left (fun acc alias ->
               let target = Hashtbl.find aliases alias in
               match Hashtbl.find_opt infos target with
               | None -> acc
               | Some imported ->
                 match Hashtbl.find_opt imported.globals name with
                 | Some g when g.exported && not (List.exists (fun (_, s) -> s = g.symbol) acc) ->
                   acc @ [target, g.symbol]
                 | _ -> acc
             ) [] !opened in
             match candidates with
             | [] -> error node (Unresolved_name name); None
             | [(_, s)] -> Some s
             | xs -> error node (Ambiguous_name (name, List.map fst xs)); None)
      | Qualified (alias, name) ->
        match Hashtbl.find_opt aliases alias with
        | None -> error node (Unknown_import_alias alias); None
        | Some target ->
          match Hashtbl.find_opt infos target with
          | None -> None
          | Some imported ->
            match Hashtbl.find_opt imported.globals name with
            | None -> error node (Unresolved_name (alias ^ "." ^ name)); None
            | Some g when not g.exported -> error node (Not_exported (alias, name)); None
            | Some g -> Some g.symbol
    in
    let rec link scopes (e : expr) : linked_expr =
      let desc = match e.desc with
        | Literal n -> LLiteral n
        | Ref name ->
          let symbol = match resolve_ref e.id scopes name with Some s -> s | None -> -1 in
          LRef (name, symbol)
        | Pair (a, b) ->
          let a' = link scopes a in
          let b' = link scopes b in
          LPair (a', b')
        | Let (name, init, body) ->
          let symbol = fresh () in
          let init' = link scopes init in
          let body' = link ((name, symbol) :: scopes) body in
          LLet (name, symbol, init', body')
      in
      { id = e.id; desc }
    in
    let declarations = List.map (fun (d : declaration) ->
      let expr = link [] d.expr in
      { id = d.id; name = d.name; exported = d.exported;
        symbol = Hashtbl.find symbols d.id; expr }
    ) m.declarations in
    { id = m.id; name = m.name; imports = m.imports; opens = m.opens; declarations }
  ) modules in
  let diagnostics = List.rev !errors in
  { diagnostics; linked = (if diagnostics = [] then Some linked_modules else None);
    graph; components }
