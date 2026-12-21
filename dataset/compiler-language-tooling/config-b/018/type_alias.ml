type typ =
  | Int
  | Bool
  | Param of string
  | Product of typ list
  | List of typ
  | Arrow of typ * typ
  | Alias of string * typ list

type declaration = {
  name : string;
  params : string list;
  body : typ;
}

type diagnostic_kind =
  | Unknown_alias
  | Arity_mismatch of { expected : int; actual : int }
  | Undeclared_parameter
  | Cyclic_alias of string list

type diagnostic = {
  kind : diagnostic_kind;
  name : string;
  chain : string list;
}

let normalize declarations types =
  let decls = Hashtbl.create (List.length declarations) in
  List.iter (fun d -> Hashtbl.add decls d.name d) declarations;
  let local_errors = Hashtbl.create (List.length declarations) in
  let adjacency = Hashtbl.create (List.length declarations) in
  List.iter
    (fun d ->
      let errors = ref [] in
      let edges = ref [] in
      let add_error kind name chain =
        errors := { kind; name; chain } :: !errors
      in
      let rec visit = function
        | Int | Bool -> ()
        | Param p ->
            if not (List.mem p d.params) then
              add_error Undeclared_parameter p [d.name]
        | Product ts -> List.iter visit ts
        | List t -> visit t
        | Arrow (a, b) -> visit a; visit b
        | Alias (name, args) ->
            (match Hashtbl.find_opt decls name with
             | None -> add_error Unknown_alias name [d.name; name]
             | Some target ->
                 edges := name :: !edges;
                 let expected = List.length target.params in
                 let actual = List.length args in
                 if expected <> actual then
                   add_error (Arity_mismatch { expected; actual }) name
                     [d.name; name]);
            List.iter visit args
      in
      visit d.body;
      Hashtbl.add local_errors d.name (List.rev !errors);
      Hashtbl.add adjacency d.name (List.rev !edges))
    declarations;
  let neighbors name = Hashtbl.find adjacency name in
  let reachable start goal =
    let seen = Hashtbl.create 16 in
    let rec search name =
      if name = goal then true
      else if Hashtbl.mem seen name then false
      else begin
        Hashtbl.add seen name ();
        List.exists search (neighbors name)
      end
    in
    search start
  in
  (* Partition by mutual reachability, retaining declaration order. *)
  let assigned = Hashtbl.create (List.length declarations) in
  let cycles = Hashtbl.create (List.length declarations) in
  let cycle_at = Hashtbl.create (List.length declarations) in
  List.iter
    (fun d ->
      if not (Hashtbl.mem assigned d.name) then begin
        let members =
          List.filter
            (fun other ->
              not (Hashtbl.mem assigned other.name)
              && reachable d.name other.name
              && reachable other.name d.name)
            declarations
        in
        List.iter (fun member -> Hashtbl.add assigned member.name ()) members;
        let cyclic =
          match members with
          | [] -> false
          | [only] -> List.mem only.name (neighbors only.name)
          | _ -> true
        in
        if cyclic then begin
          let in_component name = List.exists (fun m -> m.name = name) members in
          let rec find_path current visited =
            let rec try_neighbors = function
              | [] -> None
              | next :: rest ->
                  if not (in_component next) then try_neighbors rest
                  else if next = d.name then Some [current; next]
                  else if List.mem next visited then try_neighbors rest
                  else
                    match find_path next (next :: visited) with
                    | Some suffix -> Some (current :: suffix)
                    | None -> try_neighbors rest
            in
            try_neighbors (neighbors current)
          in
          let path =
            match find_path d.name [d.name] with
            | Some path -> path
            | None -> assert false
          in
          List.iter (fun member -> Hashtbl.add cycles member.name path) members;
          Hashtbl.add cycle_at d.name path
        end
      end)
    declarations;
  let declaration_diagnostics =
    List.concat_map
      (fun d ->
        let local = Hashtbl.find local_errors d.name in
        match Hashtbl.find_opt cycle_at d.name with
        | None -> local
        | Some path ->
            local @ [{ kind = Cyclic_alias path; name = d.name; chain = path }])
      declarations
  in
  let rec expand chain env typ =
    match typ with
    | Int -> Ok Int
    | Bool -> Ok Bool
    | Param p ->
        (match List.assoc_opt p env with
         | Some t -> Ok t
         | None -> Ok (Param p))
    | Product ts ->
        (match expand_list chain env ts with
         | Ok xs -> Ok (Product xs)
         | Error e -> Error e)
    | List t ->
        (match expand chain env t with
         | Ok x -> Ok (List x)
         | Error e -> Error e)
    | Arrow (a, b) ->
        (match expand chain env a with
         | Error e -> Error e
         | Ok a' ->
             match expand chain env b with
             | Error e -> Error e
             | Ok b' -> Ok (Arrow (a', b')))
    | Alias (name, args) ->
        let next_chain = chain @ [name] in
        (match Hashtbl.find_opt decls name with
         | None -> Error { kind = Unknown_alias; name; chain = next_chain }
         | Some d ->
             let expected = List.length d.params in
             let actual = List.length args in
             if expected <> actual then
               Error { kind = Arity_mismatch { expected; actual }; name;
                       chain = next_chain }
             else
               match Hashtbl.find local_errors name with
               | error :: _ ->
                   (* Local chains begin with the declaration name. *)
                   Error { error with chain = chain @ error.chain }
               | [] ->
                   match Hashtbl.find_opt cycles name with
                   | Some path ->
                       Error { kind = Cyclic_alias path; name; chain = next_chain }
                   | None ->
                       match expand_list next_chain env args with
                       | Error e -> Error e
                       | Ok args' ->
                           expand next_chain (List.combine d.params args') d.body)
  and expand_list chain env = function
    | [] -> Ok []
    | t :: ts ->
        match expand chain env t with
        | Error e -> Error e
        | Ok t' ->
            match expand_list chain env ts with
            | Error e -> Error e
            | Ok ts' -> Ok (t' :: ts')
  in
  (declaration_diagnostics, List.map (expand [] []) types)
