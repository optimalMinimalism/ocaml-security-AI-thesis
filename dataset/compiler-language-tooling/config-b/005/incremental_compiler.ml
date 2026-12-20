open Compiler_types

type typ = Compiler_types.typ = Int | Bool
type diagnostic = Compiler_types.diagnostic = {
  module_name : string; line : int; message : string;
}
type interface = (string * typ) list
type instruction = Compiler_types.instruction =
  | PUSH_INT of string
  | PUSH_BOOL of bool
  | LOAD_LOCAL of string
  | LOAD_IMPORTED of string * string
  | ADD | EQ
type definition = Compiler_types.definition = {
  name : string; typ : typ; exported : bool; code : instruction list;
}
type artifact = Compiler_types.artifact = {
  module_name : string; definitions : definition list; interface : interface;
}
type report = Compiler_types.report = {
  recompiled : string list;
  reused : string list;
  blocked : string list;
  failed : string list;
  removed : string list;
  diagnostics : diagnostic list;
  artifacts : artifact list;
}

type change = Set of string * string | Remove of string

type cached = {
  text : string;
  imported_interfaces : (string * interface) list;
  artifact : artifact;
}

type state = {
  sources : string Names.t;
  valid : cached Names.t;
}

let empty = { sources = Names.empty; valid = Names.empty }

let build previous changes =
  let sources =
    List.fold_left
      (fun sources -> function
        | Set (name, text) -> Names.add name text sources
        | Remove name -> Names.remove name sources)
      previous.sources changes
  in
  let removed =
    Names.bindings previous.sources
    |> List.filter_map (fun (name, _) ->
           if Names.mem name sources then None else Some name)
  in
  let parsed = Names.mapi Syntax.parse sources in
  let graph = Graph.analyze parsed in
  let valid = ref Names.empty in
  let recompiled = ref [] and reused = ref [] in
  let blocked = ref [] and failed = ref [] and diagnostics = ref [] in
  let graph_errors name =
    match Names.find_opt name graph.diagnostics with
    | None -> [] | Some errors -> errors
  in
  List.iter
    (fun name ->
      let source = Names.find name sources in
      let syntax = Names.find name parsed in
      let dependencies =
        List.fold_left
          (fun map (dependency, _) ->
            let interface =
              match Names.find_opt dependency !valid with
              | None -> None
              | Some cache -> Some cache.artifact.interface
            in
            Names.add dependency interface map)
          Names.empty syntax.Syntax.imports
      in
      let unavailable =
        Names.bindings dependencies
        |> List.filter_map (fun (name, interface) ->
               match interface with None -> Some name | Some _ -> None)
      in
      let imported_interfaces =
        Names.bindings dependencies
        |> List.filter_map (fun (name, interface) ->
               Option.map (fun interface -> name, interface) interface)
      in
      let own_errors = syntax.diagnostics @ graph_errors name in
      let reusable =
        if own_errors <> [] || unavailable <> [] then None
        else
          match Names.find_opt name previous.valid with
          | Some cache
            when cache.text = source
              && cache.imported_interfaces = imported_interfaces -> Some cache
          | _ -> None
      in
      match reusable with
      | Some cache ->
          valid := Names.add name cache !valid;
          reused := name :: !reused
      | None ->
          let artifact, type_errors = Typecheck.check name syntax dependencies in
          let errors = own_errors @ type_errors in
          if errors <> [] then (
            failed := name :: !failed;
            diagnostics := List.rev_append errors !diagnostics)
          else if unavailable <> [] then (
            blocked := name :: !blocked;
            diagnostics :=
              diagnostic name 0
                ("blocked by invalid dependencies: " ^ String.concat ", " unavailable)
              :: !diagnostics)
          else (
            let cache = { text = source; imported_interfaces; artifact } in
            valid := Names.add name cache !valid;
            recompiled := name :: !recompiled))
    graph.order;
  let sort = List.sort String.compare in
  let report = {
    recompiled = sort !recompiled;
    reused = sort !reused;
    blocked = sort !blocked;
    failed = sort !failed;
    removed;
    diagnostics = List.sort_uniq compare_diagnostic !diagnostics;
    artifacts = List.map (fun (_, cache) -> cache.artifact) (Names.bindings !valid);
  } in
  { sources; valid = !valid }, report
