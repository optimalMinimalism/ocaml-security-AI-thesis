type node_id = int
type symbol_id = int

type name = Simple of string | Qualified of string * string

module Ast = struct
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
    value : expr;
  }

  type import = { id : node_id; module_name : string; alias : string }
  type opening = { id : node_id; alias : string }
  type module_ = {
    id : node_id;
    name : string;
    imports : import list;
    opens : opening list;
    declarations : declaration list;
  }
end

module Linked = struct
  type expr = { id : node_id; desc : expr_desc }
  and expr_desc =
    | Literal of int
    | Ref of name * symbol_id
    | Pair of expr * expr
    | Let of string * symbol_id * expr * expr

  type declaration = {
    id : node_id;
    name : string;
    symbol : symbol_id;
    exported : bool;
    value : expr;
  }

  type module_ = {
    id : node_id;
    name : string;
    imports : Ast.import list;
    opens : Ast.opening list;
    declarations : declaration list;
  }
end

type diagnostic_kind =
  | Duplicate_module of string
  | Duplicate_declaration of string
  | Duplicate_alias of string
  | Missing_module of string
  | Undeclared_open_alias of string
  | Unknown_alias of string
  | Unresolved_name of name
  | Not_exported of string * string
  | Ambiguous_name of string * (string * symbol_id) list

type diagnostic = {
  node : node_id;
  module_name : string;
  kind : diagnostic_kind;
}

type import_edge = {
  node : node_id;
  source : string;
  target : string;
  alias : string;
}

type dependency_group = {
  modules : string list;
  cyclic : bool;
  self_loops : string list;
}

type graph = { vertices : string list; edges : import_edge list }
type report = {
  diagnostics : diagnostic list;
  linked : Linked.module_ list option;
  graph : graph;
  groups : dependency_group list;
}

module Strings = Map.Make (String)
module String_set = Set.Make (String)
module Int_set = Set.Make (Int)

type binding = { symbol : symbol_id; exported : bool }
type module_info = {
  ast : Ast.module_;
  globals : binding Strings.t;
  declaration_symbols : symbol_id list;
}

(* Kosaraju: traverse only existing vertices. Lists are kept in input order;
   map/set iteration order never controls symbol allocation. *)
let dependency_groups (graph : graph) =
  let empty =
    List.fold_left (fun map v -> Strings.add v [] map)
      Strings.empty graph.vertices
  in
  let adjacency, reverse =
    List.fold_left
      (fun (adj, rev) (edge : import_edge) ->
        if Strings.mem edge.source empty && Strings.mem edge.target empty then
          (Strings.add edge.source
             (edge.target :: Strings.find edge.source adj) adj,
           Strings.add edge.target
             (edge.source :: Strings.find edge.target rev) rev)
        else (adj, rev))
      (empty, empty) graph.edges
  in
  let adjacency = Strings.map List.rev adjacency in
  let reverse = Strings.map List.rev reverse in
  let seen = ref String_set.empty in
  let finished = ref [] in
  let rec visit vertex =
    if not (String_set.mem vertex !seen) then begin
      seen := String_set.add vertex !seen;
      List.iter visit (Strings.find vertex adjacency);
      finished := vertex :: !finished
    end
  in
  List.iter visit graph.vertices;
  seen := String_set.empty;
  let rec collect members vertex =
    if String_set.mem vertex !seen then members
    else begin
      seen := String_set.add vertex !seen;
      List.fold_left collect (String_set.add vertex members)
        (Strings.find vertex reverse)
    end
  in
  let groups = ref [] in
  List.iter
    (fun vertex ->
      if not (String_set.mem vertex !seen) then begin
        let members = collect String_set.empty vertex in
        let modules =
          List.filter (fun v -> String_set.mem v members) graph.vertices
        in
        let self_loops =
          List.filter
            (fun v -> List.mem v (Strings.find v adjacency)) modules
        in
        let cyclic = List.length modules > 1 || self_loops <> [] in
        groups := { modules; cyclic; self_loops } :: !groups
      end)
    !finished;
  List.rev !groups

let resolve (input : Ast.module_ list) =
  let errors = ref [] in
  let emit module_name node kind =
    errors := { module_name; node; kind } :: !errors
  in
  let next_symbol = ref 0 in
  let fresh () =
    let symbol = !next_symbol in
    incr next_symbol;
    symbol
  in
  (* Allocate all global bindings before resolving any expression. *)
  let infos =
    List.map
      (fun (ast : Ast.module_) ->
        let globals = ref Strings.empty in
        let declaration_symbols =
          List.map
            (fun (decl : Ast.declaration) ->
              let symbol = fresh () in
              if Strings.mem decl.name !globals then
                emit ast.name decl.id (Duplicate_declaration decl.name)
              else
                globals := Strings.add decl.name
                  { symbol; exported = decl.exported } !globals;
              symbol)
            ast.declarations
        in
        { ast; globals = !globals; declaration_symbols })
      input
  in
  let module_table = ref Strings.empty in
  let vertices_rev = ref [] in
  List.iter
    (fun info ->
      let ast = info.ast in
      if Strings.mem ast.name !module_table then
        emit ast.name ast.id (Duplicate_module ast.name)
      else begin
        module_table := Strings.add ast.name info !module_table;
        vertices_rev := ast.name :: !vertices_rev
      end)
    infos;
  let edges =
    List.concat_map
      (fun (ast : Ast.module_) ->
        List.map
          (fun (imp : Ast.import) ->
            { node = imp.id; source = ast.name;
              target = imp.module_name; alias = imp.alias })
          ast.imports)
      input
  in
  let graph = { vertices = List.rev !vertices_rev; edges } in
  let groups = dependency_groups graph in
  let link_module info =
    let ast = info.ast in
    (* An alias to an absent module remains declared. Its import already
       carries the root diagnostic, avoiding cascaded errors at each use. *)
    let aliases = ref Strings.empty in
    List.iter
      (fun (imp : Ast.import) ->
        let target = Strings.find_opt imp.module_name !module_table in
        if target = None then
          emit ast.name imp.id (Missing_module imp.module_name);
        if Strings.mem imp.alias !aliases then
          emit ast.name imp.id (Duplicate_alias imp.alias)
        else aliases := Strings.add imp.alias target !aliases)
      ast.imports;
    let opened_aliases = ref String_set.empty in
    let opened_rev = ref [] in
    List.iter
      (fun (opening : Ast.opening) ->
        match Strings.find_opt opening.alias !aliases with
        | None ->
            emit ast.name opening.id (Undeclared_open_alias opening.alias)
        | Some target ->
            if not (String_set.mem opening.alias !opened_aliases) then begin
              opened_aliases := String_set.add opening.alias !opened_aliases;
              match target with
              | None -> ()
              | Some target -> opened_rev := target :: !opened_rev
            end)
      ast.opens;
    let opened = List.rev !opened_rev in
    let find_simple locals node name =
      match Strings.find_opt name locals with
      | Some symbol -> Some symbol
      | None ->
          match Strings.find_opt name info.globals with
          | Some binding -> Some binding.symbol
          | None ->
              let _, candidates_rev =
                List.fold_left
                  (fun (seen, candidates) target ->
                    match Strings.find_opt name target.globals with
                    | Some binding
                      when binding.exported &&
                           not (Int_set.mem binding.symbol seen) ->
                        (Int_set.add binding.symbol seen,
                         (target.ast.name, binding.symbol) :: candidates)
                    | _ -> (seen, candidates))
                  (Int_set.empty, []) opened
              in
              match List.rev candidates_rev with
              | [] ->
                  emit ast.name node (Unresolved_name (Simple name));
                  None
              | [(_, symbol)] -> Some symbol
              | candidates ->
                  emit ast.name node (Ambiguous_name (name, candidates));
                  None
    in
    let find_qualified node alias name =
      match Strings.find_opt alias !aliases with
      | None -> emit ast.name node (Unknown_alias alias); None
      | Some None -> None
      | Some (Some target) ->
          match Strings.find_opt name target.globals with
          | None ->
              emit ast.name node
                (Unresolved_name (Qualified (alias, name)));
              None
          | Some binding when binding.exported -> Some binding.symbol
          | Some _ ->
              emit ast.name node (Not_exported (target.ast.name, name));
              None
    in
    (* None propagates failure, but all sibling expressions are still visited. *)
    let rec link_expr locals (expr : Ast.expr) : Linked.expr option =
      let wrap desc = Some Linked.{ id = expr.id; desc } in
      match expr.desc with
      | Ast.Literal value -> wrap (Linked.Literal value)
      | Ast.Ref name ->
          let symbol =
            match name with
            | Simple name -> find_simple locals expr.id name
            | Qualified (alias, name) -> find_qualified expr.id alias name
          in
          Option.map
            (fun symbol -> Linked.{ id = expr.id; desc = Ref (name, symbol) })
            symbol
      | Ast.Pair (left, right) ->
          let left = link_expr locals left in
          let right = link_expr locals right in
          (match left, right with
           | Some left, Some right -> wrap (Linked.Pair (left, right))
           | _ -> None)
      | Ast.Let (name, init, body) ->
          let symbol = fresh () in
          let init = link_expr locals init in
          let body = link_expr (Strings.add name symbol locals) body in
          (match init, body with
           | Some init, Some body ->
               wrap (Linked.Let (name, symbol, init, body))
           | _ -> None)
    in
    let declarations =
      List.map2
        (fun (decl : Ast.declaration) symbol ->
          let value = link_expr Strings.empty decl.value in
          Option.map
            (fun value ->
              Linked.{ id = decl.id; name = decl.name; symbol;
                       exported = decl.exported; value })
            value)
        ast.declarations info.declaration_symbols
    in
    if List.for_all Option.is_some declarations then
      Some Linked.{ id = ast.id; name = ast.name;
                    imports = ast.imports; opens = ast.opens;
                    declarations = List.filter_map Fun.id declarations }
    else None
  in
  let linked_modules = List.map link_module infos in
  let diagnostics = List.rev !errors in
  let linked =
    if diagnostics = [] && List.for_all Option.is_some linked_modules then
      Some (List.filter_map Fun.id linked_modules)
    else None
  in
  { diagnostics; linked; graph; groups }
