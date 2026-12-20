open Compiler_types

type analysis = {
  order : string list;
  diagnostics : diagnostic list Names.t;
}

let analyze (modules : Syntax.parsed Names.t) =
  let names = List.map fst (Names.bindings modules) in
  let dependencies name =
    let parsed = Names.find name modules in
    List.filter_map
      (fun (dependency, _) ->
        if Names.mem dependency modules then Some dependency else None)
      parsed.Syntax.imports
  in
  let reachable start =
    let rec visit seen name =
      if Name_set.mem name seen then seen
      else
        List.fold_left visit (Name_set.add name seen) (dependencies name)
    in
    visit Name_set.empty start
  in
  let reach =
    List.fold_left (fun map name -> Names.add name (reachable name) map)
      Names.empty names
  in
  (* Mutual reachability partitions the graph into strongly connected components.
     This deliberately simple algorithm suits small interactive module graphs. *)
  let rec components remaining acc =
    match remaining with
    | [] -> List.rev acc
    | first :: _ ->
        let same name =
          Name_set.mem name (Names.find first reach)
          && Name_set.mem first (Names.find name reach)
        in
        let members, rest = List.partition same remaining in
        components rest (members :: acc)
  in
  let components = components names [] in
  let representative =
    List.fold_left
      (fun map members ->
        let first = List.hd members in
        List.fold_left (fun map name -> Names.add name first map) map members)
      Names.empty components
  in
  let diagnostics = ref Names.empty in
  let add name line message =
    let previous =
      match Names.find_opt name !diagnostics with Some ds -> ds | None -> []
    in
    diagnostics :=
      Names.add name (diagnostic name line message :: previous) !diagnostics
  in
  Names.iter
    (fun name parsed ->
      List.iter
        (fun (dependency, line) ->
          if not (Names.mem dependency modules) then
            add name line ("missing import: " ^ dependency))
        parsed.Syntax.imports)
    modules;
  List.iter
    (fun members ->
      let cyclic =
        match members with
        | [name] -> List.mem name (dependencies name)
        | _ -> true
      in
      if cyclic then
        List.iter (fun name -> add name 0 "dependency cycle") members)
    components;
  (* Kahn's algorithm on the condensation graph; the smallest ready component
     wins, and names inside a component are also sorted. *)
  let rec schedule done_ remaining reversed =
    match remaining with
    | [] -> List.rev reversed
    | _ ->
        let ready members =
          let own = List.hd members in
          List.for_all
            (fun name ->
              List.for_all
                (fun dependency ->
                  let target = Names.find dependency representative in
                  target = own || Name_set.mem target done_)
                (dependencies name))
            members
        in
        let selected = List.find ready remaining in
        let own = List.hd selected in
        let remaining = List.filter (fun group -> List.hd group <> own) remaining in
        schedule (Name_set.add own done_) remaining
          (List.rev_append selected reversed)
  in
  { order = schedule Name_set.empty components [];
    diagnostics = !diagnostics }
