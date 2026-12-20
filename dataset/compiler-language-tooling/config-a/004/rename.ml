type expr = { id : int; node : node }
and node =
  | Int of int
  | Var of string
  | Add of expr * expr
  | Fun of string * expr
  | Apply of expr * expr
  | Let of string * expr * expr

type error =
  | Selection_absent
  | Invalid_name of string
  | Scope_conflict of int list

module Id_map = Map.Make (Int)

let valid_name name =
  let first = function
    | 'a' .. 'z' | '_' -> true
    | _ -> false
  in
  let rest = function
    | 'a' .. 'z' | 'A' .. 'Z' | '0' .. '9' | '_' -> true
    | _ -> false
  in
  String.length name > 0
  && first name.[0]
  && String.for_all rest name
  && not (List.mem name ["let"; "in"; "fun"])

let rec selected_name expr binder_id =
  match expr.node with
  | Fun (name, _) | Let (name, _, _) when expr.id = binder_id ->
      Some name
  | Int _ | Var _ -> None
  | Fun (_, body) -> selected_name body binder_id
  | Add (left, right) | Apply (left, right) | Let (_, left, right) ->
      match selected_name left binder_id with
      | Some _ as found -> found
      | None -> selected_name right binder_id

(* Ogni riferimento viene associato all'identificativo del legame visibile;
   None rappresenta un riferimento libero. L'ambiente piu interno viene prima. *)
let resolutions expr =
  let rec visit env acc expr =
    match expr.node with
    | Int _ -> acc
    | Var name -> Id_map.add expr.id (List.assoc_opt name env) acc
    | Add (left, right) | Apply (left, right) ->
        let acc = visit env acc left in
        visit env acc right
    | Fun (name, body) ->
        visit ((name, expr.id) :: env) acc body
    | Let (name, init, body) ->
        let acc = visit env acc init in
        visit ((name, expr.id) :: env) acc body
  in
  visit [] Id_map.empty expr

let rename expr ~binder_id ~new_name =
  match selected_name expr binder_id with
  | None -> Error Selection_absent
  | Some _ when not (valid_name new_name) -> Error (Invalid_name new_name)
  | Some old_name when old_name = new_name -> Ok (expr, [])
  | Some _ ->
      let before = resolutions expr in
      let rec rewrite expr =
        let node =
          match expr.node with
          | Int _ as node -> node
          | Var name ->
              if Id_map.find expr.id before = Some binder_id then
                Var new_name
              else Var name
          | Add (left, right) -> Add (rewrite left, rewrite right)
          | Apply (left, right) -> Apply (rewrite left, rewrite right)
          | Fun (name, body) ->
              let name = if expr.id = binder_id then new_name else name in
              Fun (name, rewrite body)
          | Let (name, init, body) ->
              let name = if expr.id = binder_id then new_name else name in
              Let (name, rewrite init, rewrite body)
        in
        { expr with node }
      in
      let renamed = rewrite expr in
      let after = resolutions renamed in
      let conflicts =
        Id_map.fold
          (fun id binding acc ->
            if binding = Id_map.find id after then acc else id :: acc)
          before []
        |> List.sort Int.compare
      in
      if conflicts <> [] then Error (Scope_conflict conflicts)
      else
        let modified =
          Id_map.fold
            (fun id binding acc ->
              if binding = Some binder_id then id :: acc else acc)
            before [binder_id]
          |> List.sort_uniq Int.compare
        in
        Ok (renamed, modified)
