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

module Int_map = Map.Make (Int)

let valid_name name =
  let length = String.length name in
  let first = function
    | 'a' .. 'z' | '_' -> true
    | _ -> false
  in
  let rest = function
    | 'a' .. 'z' | 'A' .. 'Z' | '0' .. '9' | '_' -> true
    | _ -> false
  in
  let rec check i =
    i = length || (rest name.[i] && check (i + 1))
  in
  length > 0 && first name.[0] && check 1
  && name <> "let" && name <> "in" && name <> "fun"

let rec find_binder binder_id expr =
  if expr.id = binder_id then
    match expr.node with
    | Fun (name, _) | Let (name, _, _) -> Some name
    | _ -> None
  else
    match expr.node with
    | Int _ | Var _ -> None
    | Fun (_, body) -> find_binder binder_id body
    | Add (left, right) | Apply (left, right) ->
        (match find_binder binder_id left with
         | Some _ as result -> result
         | None -> find_binder binder_id right)
    | Let (_, init, body) ->
        (match find_binder binder_id init with
         | Some _ as result -> result
         | None -> find_binder binder_id body)

let resolve expr =
  let rec visit env refs expr =
    match expr.node with
    | Int _ -> refs
    | Var name ->
        let binding = List.assoc_opt name env in
        Int_map.add expr.id binding refs
    | Add (left, right) | Apply (left, right) ->
        let refs = visit env refs left in
        visit env refs right
    | Fun (name, body) -> visit ((name, expr.id) :: env) refs body
    | Let (name, init, body) ->
        let refs = visit env refs init in
        visit ((name, expr.id) :: env) refs body
  in
  visit [] Int_map.empty expr

let rename expr ~binder_id ~new_name =
  match find_binder binder_id expr with
  | None -> Error Selection_absent
  | Some old_name ->
      if not (valid_name new_name) then Error (Invalid_name new_name)
      else if new_name = old_name then Ok (expr, [])
      else
        let before = resolve expr in
        let rec transform changed expr =
          match expr.node with
          | Int _ -> (expr, changed)
          | Var _ ->
              if Int_map.find expr.id before = Some binder_id then
                ({ expr with node = Var new_name }, expr.id :: changed)
              else (expr, changed)
          | Add (left, right) ->
              let left, changed = transform changed left in
              let right, changed = transform changed right in
              ({ expr with node = Add (left, right) }, changed)
          | Apply (left, right) ->
              let left, changed = transform changed left in
              let right, changed = transform changed right in
              ({ expr with node = Apply (left, right) }, changed)
          | Fun (name, body) ->
              let body, changed = transform changed body in
              if expr.id = binder_id then
                ({ expr with node = Fun (new_name, body) }, expr.id :: changed)
              else ({ expr with node = Fun (name, body) }, changed)
          | Let (name, init, body) ->
              let init, changed = transform changed init in
              let body, changed = transform changed body in
              if expr.id = binder_id then
                ({ expr with node = Let (new_name, init, body) }, expr.id :: changed)
              else ({ expr with node = Let (name, init, body) }, changed)
        in
        let renamed, changed = transform [] expr in
        let after = resolve renamed in
        let conflicts =
          Int_map.fold
            (fun id binding acc ->
              if Int_map.find id after <> binding then id :: acc else acc)
            before []
          |> List.sort Int.compare
        in
        if conflicts <> [] then Error (Scope_conflict conflicts)
        else Ok (renamed, List.sort Int.compare changed)
