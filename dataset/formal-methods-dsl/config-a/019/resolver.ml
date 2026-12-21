type node_id = int
type symbol_id = int

type name = Simple of string | Qualified of string * string

type expr = { id : node_id; desc : expr_desc }
and expr_desc =
  | Literal of int
  | Ref of name
  | Pair of expr * expr
  | Let of string * expr * expr

type declaration = { id : node_id; name : string; exported : bool; value : expr }
type import = { id : node_id; module_name : string; alias : string }
type opened = { id : node_id; alias : string }
type modul = {
  id : node_id;
  name : string;
  imports : import list;
  opens : opened list;
  declarations : declaration list;
}

type linked_expr = { id : node_id; desc : linked_expr_desc }
and linked_expr_desc =
  | LLiteral of int
  | LRef of symbol_id
  | LPair of linked_expr * linked_expr
  | LLet of string * symbol_id * linked_expr * linked_expr

type linked_declaration = {
  id : node_id;
  name : string;
  exported : bool;
  symbol : symbol_id;
  value : linked_expr;
}
type linked_module = { source : modul; declarations : linked_declaration list }

type diagnostic_kind =
  | Duplicate_module of string
  | Duplicate_declaration of string
  | Duplicate_alias of string
  | Unknown_module of string
  | Unknown_open_alias of string
  | Unknown_qualifier of string
  | Unresolved_name of string
  | Not_exported of string * string
  | Ambiguous_name of string * string list

type diagnostic = { node : node_id; kind : diagnostic_kind }
type dependency = { from_module : string; to_module : string; import_node : node_id }
type component = { modules : string list; cyclic : bool; self_loops : string list }
type outcome = Linked of linked_module list | Errors of diagnostic list
type report = { outcome : outcome; graph : dependency list; components : component list }

type module_info = {
  ast : modul;
  globals : (string, declaration * symbol_id) Hashtbl.t;
  aliases : (string, string) Hashtbl.t;
}

let resolve (modules : modul list) =
  let diagnostics = ref [] in
  let error node kind = diagnostics := { node; kind } :: !diagnostics in
  let next_symbol = ref 0 in
  let fresh () = let n = !next_symbol in incr next_symbol; n in
  let registry = Hashtbl.create 16 in
  let infos = List.map (fun (m : modul) ->
    let info = { ast = m; globals = Hashtbl.create 16; aliases = Hashtbl.create 8 } in
    if Hashtbl.mem registry m.name then error m.id (Duplicate_module m.name)
    else Hashtbl.add registry m.name info;
    info) modules in
  (* Allocate all global symbols first, in input order. Each declaration gets
     an ID even if it is a duplicate; duplicates prevent a linked result. *)
  let declaration_symbols = Hashtbl.create 32 in
  List.iter (fun info ->
    List.iter (fun (d : declaration) ->
      let symbol = fresh () in
      Hashtbl.replace declaration_symbols d.id symbol;
      if Hashtbl.mem info.globals d.name then error d.id (Duplicate_declaration d.name)
      else Hashtbl.add info.globals d.name (d, symbol)) info.ast.declarations) infos;
  let graph_rev = ref [] in
  List.iter (fun info ->
    List.iter (fun (i : import) ->
      graph_rev := { from_module = info.ast.name; to_module = i.module_name; import_node = i.id } :: !graph_rev;
      if Hashtbl.mem info.aliases i.alias then error i.id (Duplicate_alias i.alias)
      else Hashtbl.add info.aliases i.alias i.module_name;
      if not (Hashtbl.mem registry i.module_name) then error i.id (Unknown_module i.module_name)) info.ast.imports;
    List.iter (fun (o : opened) ->
      if not (Hashtbl.mem info.aliases o.alias) then error o.id (Unknown_open_alias o.alias)) info.ast.opens) infos;
  let graph = List.rev !graph_rev in
  (* Tarjan's algorithm, visiting vertices and edges in input order. Edges to
     missing modules remain in the graph but do not participate in SCCs. *)
  let index = ref 0 in
  let indices = Hashtbl.create 16 and low = Hashtbl.create 16 in
  let on_stack = Hashtbl.create 16 and stack = Stack.create () in
  let components_rev = ref [] in
  let order = Hashtbl.create 16 in
  List.iteri (fun i (m : modul) -> if not (Hashtbl.mem order m.name) then Hashtbl.add order m.name i) modules;
  let successors v =
    List.filter_map (fun e ->
      if e.from_module = v && Hashtbl.mem registry e.to_module then Some e.to_module else None) graph in
  let rec visit v =
    Hashtbl.add indices v !index;
    Hashtbl.add low v !index;
    incr index;
    Stack.push v stack;
    Hashtbl.replace on_stack v true;
    List.iter (fun w ->
      if not (Hashtbl.mem indices w) then begin
        visit w;
        Hashtbl.replace low v (min (Hashtbl.find low v) (Hashtbl.find low w))
      end else if Option.value (Hashtbl.find_opt on_stack w) ~default:false then
        Hashtbl.replace low v (min (Hashtbl.find low v) (Hashtbl.find indices w))) (successors v);
    if Hashtbl.find low v = Hashtbl.find indices v then begin
      let rec pop acc =
        let w = Stack.pop stack in
        Hashtbl.replace on_stack w false;
        let acc = w :: acc in
        if w = v then acc else pop acc in
      let members = List.sort (fun a b -> compare (Hashtbl.find order a) (Hashtbl.find order b)) (pop []) in
      let self_loops = List.filter (fun m -> List.exists (fun e -> e.from_module = m && e.to_module = m) graph) members in
      components_rev := { modules = members; cyclic = List.length members > 1 || self_loops <> []; self_loops } :: !components_rev
    end in
  List.iter (fun (m : modul) -> if not (Hashtbl.mem indices m.name) then visit m.name) modules;
  let components = List.rev !components_rev in
  let linked = List.map (fun info ->
    let opened_modules =
      let seen = Hashtbl.create 8 in
      List.filter_map (fun (o : opened) ->
        if Hashtbl.mem seen o.alias then None else begin
          Hashtbl.add seen o.alias ();
          match Hashtbl.find_opt info.aliases o.alias with
          | None -> None
          | Some target -> Option.map (fun target_info -> (target, target_info)) (Hashtbl.find_opt registry target)
        end) info.ast.opens in
    let rec link env (e : expr) =
      let desc = match e.desc with
        | Literal n -> LLiteral n
        | Pair (a, b) ->
            let a' = link env a in
            let b' = link env b in
            LPair (a', b')
        | Let (name, init, body) ->
            let symbol = fresh () in
            let init' = link env init in
            let body' = link ((name, symbol) :: env) body in
            LLet (name, symbol, init', body')
        | Ref (Simple name) ->
            let found = match List.assoc_opt name env with
              | Some symbol -> Some symbol
              | None -> (match Hashtbl.find_opt info.globals name with
                  | Some (_, symbol) -> Some symbol
                  | None ->
                      let candidates = List.filter_map (fun (target, target_info) ->
                        match Hashtbl.find_opt target_info.globals name with
                        | Some (d, symbol) when d.exported -> Some (target, symbol)
                        | _ -> None) opened_modules in
                      (* Multiple aliases to the same module identify one symbol. *)
                      let unique = List.fold_left (fun acc (target, symbol) ->
                        if List.exists (fun (_, s) -> s = symbol) acc then acc
                        else acc @ [target, symbol]) [] candidates in
                      match unique with
                      | [] -> error e.id (Unresolved_name name); None
                      | [(_, symbol)] -> Some symbol
                      | _ -> error e.id (Ambiguous_name (name, List.map fst unique)); None) in
            LRef (Option.value found ~default:(-1))
        | Ref (Qualified (alias, name)) ->
            let found = match Hashtbl.find_opt info.aliases alias with
              | None -> error e.id (Unknown_qualifier alias); None
              | Some target -> (match Hashtbl.find_opt registry target with
                  | None -> None
                  | Some target_info -> (match Hashtbl.find_opt target_info.globals name with
                      | None -> error e.id (Unresolved_name (alias ^ "." ^ name)); None
                      | Some (d, symbol) ->
                          if d.exported then Some symbol
                          else (error e.id (Not_exported (target, name)); None))) in
            LRef (Option.value found ~default:(-1)) in
      { id = e.id; desc } in
    let declarations = List.map (fun (d : declaration) ->
      let value = link [] d.value in
      { id = d.id; name = d.name; exported = d.exported;
        symbol = Hashtbl.find declaration_symbols d.id; value }) info.ast.declarations in
    { source = info.ast; declarations }) infos in
  let outcome = match List.rev !diagnostics with [] -> Linked linked | errors -> Errors errors in
  { outcome; graph; components }
