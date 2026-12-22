type node_id = int
type symbol_id = int

module Ast = struct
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
end

module Linked = struct
  type expr = { id : node_id; desc : expr_desc }
  and expr_desc =
    | Literal of int
    | Ref of Ast.name * symbol_id
    | Pair of expr * expr
    | Let of string * symbol_id * expr * expr

  type declaration = {
    id : node_id;
    name : string;
    exported : bool;
    symbol : symbol_id;
    expr : expr;
  }
  type modul = {
    id : node_id;
    name : string;
    imports : Ast.import list;
    opens : Ast.open_alias list;
    declarations : declaration list;
  }
end

type candidate = {
  module_name : string;
  name : string;
  symbol : symbol_id;
}

type diagnostic_kind =
  | Duplicate_module of { name : string; first_id : node_id }
  | Duplicate_global of { name : string; first_id : node_id }
  | Duplicate_import_alias of { alias : string; first_id : node_id }
  | Unknown_import_module of string
  | Unknown_open_alias of string
  | Unknown_import_alias of string
  | Unresolved_name of string
  | Unknown_member of { target_module : string; name : string }
  | Non_exported_member of { target_module : string; name : string }
  | Ambiguous_name of { name : string; candidates : candidate list }

type diagnostic = {
  module_name : string;
  node_id : node_id;
  kind : diagnostic_kind;
}

type edge = {
  source : string;
  target : string;
  alias : string;
  import_id : node_id;
  target_exists : bool;
}
type graph = { modules : string list; edges : edge list }
type component = { members : string list; cyclic : bool; self_loop : bool }
type report = {
  linked : Linked.modul list option;
  diagnostics : diagnostic list;
  graph : graph;
  components : component list;
}

type global_binding = { declaration : Ast.declaration; symbol : symbol_id }
type module_env = {
  ast : Ast.modul;
  declarations : global_binding list;
  globals : (string, global_binding) Hashtbl.t;
  aliases : (string, Ast.import * module_env option) Hashtbl.t;
  mutable opened : module_env list;
}

let strongly_connected (graph : graph) =
  let adjacency = Hashtbl.create 16 in
  let rank = Hashtbl.create 16 in
  List.iteri (fun i name ->
    Hashtbl.add rank name i;
    Hashtbl.add adjacency name []) graph.modules;
  List.iter (fun (e : edge) ->
    if e.target_exists then
      Hashtbl.replace adjacency e.source
        (e.target :: Hashtbl.find adjacency e.source)) graph.edges;
  List.iter (fun name ->
    Hashtbl.replace adjacency name
      (List.rev (Hashtbl.find adjacency name))) graph.modules;
  let indices = Hashtbl.create 16 in
  let low = Hashtbl.create 16 in
  let active = Hashtbl.create 16 in
  let stack = Stack.create () in
  let next = ref 0 in
  let groups = ref [] in
  let by_input a b = compare (Hashtbl.find rank a) (Hashtbl.find rank b) in
  let rec visit v =
    let index = !next in
    incr next;
    Hashtbl.add indices v index;
    Hashtbl.add low v index;
    Stack.push v stack;
    Hashtbl.replace active v true;
    List.iter (fun w ->
      if not (Hashtbl.mem indices w) then begin
        visit w;
        Hashtbl.replace low v
          (min (Hashtbl.find low v) (Hashtbl.find low w))
      end else if Hashtbl.find_opt active w = Some true then
        Hashtbl.replace low v
          (min (Hashtbl.find low v) (Hashtbl.find indices w)))
      (Hashtbl.find adjacency v);
    if Hashtbl.find low v = Hashtbl.find indices v then begin
      let members = ref [] in
      let finished = ref false in
      while not !finished do
        let w = Stack.pop stack in
        Hashtbl.replace active w false;
        members := w :: !members;
        finished := w = v
      done;
      let members = List.sort by_input !members in
      let self_loop = List.exists (fun name ->
        List.exists (( = ) name) (Hashtbl.find adjacency name)) members in
      groups := { members; self_loop;
                  cyclic = self_loop || List.length members > 1 } :: !groups
    end
  in
  List.iter (fun v -> if not (Hashtbl.mem indices v) then visit v) graph.modules;
  List.sort (fun a b ->
    by_input (List.hd a.members) (List.hd b.members)) !groups

let resolve (input : Ast.modul list) : report =
  let errors = ref [] in
  let emit module_name node_id kind =
    errors := { module_name; node_id; kind } :: !errors
  in
  let next_symbol = ref 0 in
  let fresh () =
    let result = !next_symbol in
    incr next_symbol;
    result
  in
  (* All globals are installed before any expression is visited. *)
  let envs = List.map (fun (ast : Ast.modul) ->
    let globals = Hashtbl.create 16 in
    let declarations = List.map (fun (d : Ast.declaration) ->
      let binding = { declaration = d; symbol = fresh () } in
      (match Hashtbl.find_opt globals d.name with
       | None -> Hashtbl.add globals d.name binding
       | Some first -> emit ast.name d.id
           (Duplicate_global { name = d.name; first_id = first.declaration.id }));
      binding) ast.declarations in
    { ast; declarations; globals; aliases = Hashtbl.create 16; opened = [] }) input
  in
  let modules = Hashtbl.create 16 in
  let module_names = ref [] in
  List.iter (fun env ->
    match Hashtbl.find_opt modules env.ast.name with
    | None ->
        Hashtbl.add modules env.ast.name env;
        module_names := env.ast.name :: !module_names
    | Some first -> emit env.ast.name env.ast.id
        (Duplicate_module { name = env.ast.name; first_id = first.ast.id })) envs;
  let edges = ref [] in
  List.iter (fun env ->
    List.iter (fun (i : Ast.import) ->
      let target = Hashtbl.find_opt modules i.module_name in
      edges := { source = env.ast.name; target = i.module_name;
                 alias = i.alias; import_id = i.id;
                 target_exists = Option.is_some target } :: !edges;
      (match target with
       | None -> emit env.ast.name i.id (Unknown_import_module i.module_name)
       | Some _ -> ());
      match Hashtbl.find_opt env.aliases i.alias with
      | None -> Hashtbl.add env.aliases i.alias (i, target)
      | Some (first, _) -> emit env.ast.name i.id
          (Duplicate_import_alias { alias = i.alias; first_id = first.id }))
      env.ast.imports;
    let seen_aliases = Hashtbl.create 16 in
    let opened = ref [] in
    List.iter (fun (o : Ast.open_alias) ->
      match Hashtbl.find_opt env.aliases o.alias with
      | None -> emit env.ast.name o.id (Unknown_open_alias o.alias)
      | Some (_, target) ->
          if not (Hashtbl.mem seen_aliases o.alias) then begin
            Hashtbl.add seen_aliases o.alias ();
            match target with
            | None -> ()
            | Some target -> opened := target :: !opened
          end) env.ast.opens;
    env.opened <- List.rev !opened) envs;
  let graph = { modules = List.rev !module_names; edges = List.rev !edges } in
  let components = strongly_connected graph in
  let lookup env locals id name =
    let fail kind = emit env.ast.name id kind; None in
    match name with
    | Ast.Qualified (alias, member) ->
        (match Hashtbl.find_opt env.aliases alias with
         | None -> fail (Unknown_import_alias alias)
         | Some (_, None) ->
             (* The missing target was diagnosed at the import. *)
             None
         | Some (_, Some target) ->
             match Hashtbl.find_opt target.globals member with
             | None -> fail (Unknown_member {
                 target_module = target.ast.name; name = member })
             | Some binding when not binding.declaration.exported ->
                 fail (Non_exported_member {
                   target_module = target.ast.name; name = member })
             | Some binding -> Some binding.symbol)
    | Ast.Simple member ->
        match List.assoc_opt member locals with
        | Some symbol -> Some symbol
        | None ->
            match Hashtbl.find_opt env.globals member with
            | Some binding -> Some binding.symbol
            | None ->
                let seen_symbols = Hashtbl.create 16 in
                let candidates = List.filter_map (fun target ->
                  match Hashtbl.find_opt target.globals member with
                  | Some binding when binding.declaration.exported ->
                      if Hashtbl.mem seen_symbols binding.symbol then None
                      else begin
                        Hashtbl.add seen_symbols binding.symbol ();
                        Some { module_name = target.ast.name;
                               name = member; symbol = binding.symbol }
                      end
                  | _ -> None) env.opened in
                match candidates with
                | [] -> fail (Unresolved_name member)
                | [candidate] -> Some candidate.symbol
                | _ -> fail (Ambiguous_name { name = member; candidates })
  in
  let rec expression env locals (e : Ast.expr) : Linked.expr option =
    let node (desc : Linked.expr_desc) : Linked.expr option =
      Some { id = e.id; desc }
    in
    match e.desc with
    | Ast.Literal value -> node (Linked.Literal value)
    | Ast.Ref name ->
        (match lookup env locals e.id name with
         | None -> None
         | Some symbol -> node (Linked.Ref (name, symbol)))
    | Ast.Pair (left, right) ->
        let left = expression env locals left in
        let right = expression env locals right in
        (match left, right with
         | Some left, Some right -> node (Linked.Pair (left, right))
         | _ -> None)
    | Ast.Let (name, init, body) ->
        let init = expression env locals init in
        let symbol = fresh () in
        (* Each Let introduces a separate scope, only for its body. *)
        let body = expression env ((name, symbol) :: locals) body in
        (match init, body with
         | Some init, Some body -> node (Linked.Let (name, symbol, init, body))
         | _ -> None)
  in
  let linked = List.map (fun env ->
    let declarations = List.filter_map (fun binding ->
      let d = binding.declaration in
      match expression env [] d.expr with
      | None -> None
      | Some expr ->
          Some ({ id = d.id; name = d.name; exported = d.exported;
                  symbol = binding.symbol; expr } : Linked.declaration))
      env.declarations in
    ({ id = env.ast.id; name = env.ast.name;
       imports = env.ast.imports; opens = env.ast.opens;
       declarations } : Linked.modul)) envs in
  let diagnostics = List.rev !errors in
  { linked = (if diagnostics = [] then Some linked else None);
    diagnostics; graph; components }
