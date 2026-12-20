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

module Names = Map.Make (String)
module Ids = Map.Make (Int)

let valid_name name =
  let first = function 'a' .. 'z' | '_' -> true | _ -> false in
  let rest = function
    | 'a' .. 'z' | 'A' .. 'Z' | '0' .. '9' | '_' -> true
    | _ -> false
  in
  let n = String.length name in
  let rec check i =
    i = n || (rest name.[i] && check (i + 1))
  in
  n > 0
  && first name.[0]
  && check 1
  && name <> "let"
  && name <> "in"
  && name <> "fun"

let rec selected_name tree binder_id =
  let search_pair left right =
    match selected_name left binder_id with
    | Some _ as found -> found
    | None -> selected_name right binder_id
  in
  if tree.id = binder_id then
    match tree.node with
    | Fun (name, _) | Let (name, _, _) -> Some name
    | _ -> None
  else
    match tree.node with
    | Int _ | Var _ -> None
    | Fun (_, body) -> selected_name body binder_id
    | Add (left, right) | Apply (left, right) -> search_pair left right
    | Let (_, init, body) -> search_pair init body

(* Ogni riferimento viene associato all'id del legame visibile;
   None rappresenta un riferimento libero. *)
let resolutions tree =
  let rec walk env references tree =
    match tree.node with
    | Int _ -> references
    | Var name ->
        Ids.add tree.id (Names.find_opt name env) references
    | Add (left, right) | Apply (left, right) ->
        let references = walk env references left in
        walk env references right
    | Fun (name, body) ->
        walk (Names.add name tree.id env) references body
    | Let (name, init, body) ->
        let references = walk env references init in
        walk (Names.add name tree.id env) references body
  in
  walk Names.empty Ids.empty tree

let rewrite tree original binder_id new_name =
  let changed = ref [] in
  let mark tree node =
    changed := tree.id :: !changed;
    { tree with node }
  in
  let rec walk tree =
    match tree.node with
    | Int _ -> tree
    | Var _ ->
        if Ids.find tree.id original = Some binder_id then
          mark tree (Var new_name)
        else tree
    | Add (left, right) ->
        let left = walk left in
        let right = walk right in
        { tree with node = Add (left, right) }
    | Apply (fn, arg) ->
        let fn = walk fn in
        let arg = walk arg in
        { tree with node = Apply (fn, arg) }
    | Fun (name, body) ->
        let body = walk body in
        if tree.id = binder_id then mark tree (Fun (new_name, body))
        else { tree with node = Fun (name, body) }
    | Let (name, init, body) ->
        let init = walk init in
        let body = walk body in
        if tree.id = binder_id then
          mark tree (Let (new_name, init, body))
        else { tree with node = Let (name, init, body) }
  in
  let renamed = walk tree in
  renamed, List.sort Int.compare !changed

let rename tree ~binder_id ~new_name =
  match selected_name tree binder_id with
  | None -> Error Selection_absent
  | Some _ when not (valid_name new_name) -> Error (Invalid_name new_name)
  | Some current when current = new_name -> Ok (tree, [])
  | Some _ ->
      let original = resolutions tree in
      let renamed, modified = rewrite tree original binder_id new_name in
      let updated = resolutions renamed in
      let conflicts =
        Ids.fold
          (fun reference_id binding acc ->
            if binding = Ids.find reference_id updated then acc
            else reference_id :: acc)
          original []
        |> List.sort Int.compare
      in
      match conflicts with
      | [] -> Ok (renamed, modified)
      | _ -> Error (Scope_conflict conflicts)
