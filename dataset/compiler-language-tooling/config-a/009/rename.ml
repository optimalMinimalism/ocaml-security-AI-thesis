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
  let first = function 'a' .. 'z' | '_' -> true | _ -> false in
  let rest = function
    | 'a' .. 'z' | 'A' .. 'Z' | '0' .. '9' | '_' -> true
    | _ -> false
  in
  let length = String.length name in
  length > 0 && first name.[0]
  && name <> "let" && name <> "in" && name <> "fun"
  && let rec check i = i = length || (rest name.[i] && check (i + 1)) in
     check 1

let rec find_binder target expr =
  if expr.id = target then
    match expr.node with
    | Fun (name, _) | Let (name, _, _) -> Some name
    | _ -> None
  else
    match expr.node with
    | Int _ | Var _ -> None
    | Fun (_, body) -> find_binder target body
    | Add (left, right) | Apply (left, right) ->
        (match find_binder target left with
         | Some _ as result -> result
         | None -> find_binder target right)
    | Let (_, init, body) ->
        (match find_binder target init with
         | Some _ as result -> result
         | None -> find_binder target body)

let resolve expr =
  let rec visit env bindings expr =
    match expr.node with
    | Int _ -> bindings
    | Var name -> Int_map.add expr.id (List.assoc_opt name env) bindings
    | Add (left, right) | Apply (left, right) ->
        let bindings = visit env bindings left in
        visit env bindings right
    | Fun (name, body) -> visit ((name, expr.id) :: env) bindings body
    | Let (name, init, body) ->
        let bindings = visit env bindings init in
        visit ((name, expr.id) :: env) bindings body
  in
  visit [] Int_map.empty expr

let rename expr ~binder_id ~new_name =
  match find_binder binder_id expr with
  | None -> Error Selection_absent
  | Some _ when not (valid_name new_name) -> Error (Invalid_name new_name)
  | Some old_name when old_name = new_name -> Ok (expr, [])
  | Some _ ->
      let before = resolve expr in
      let rec transform expr =
        let node =
          match expr.node with
          | Int _ as node -> node
          | Var _ when Int_map.find expr.id before = Some binder_id -> Var new_name
          | Var _ as node -> node
          | Add (left, right) -> Add (transform left, transform right)
          | Apply (left, right) -> Apply (transform left, transform right)
          | Fun (name, body) ->
              Fun ((if expr.id = binder_id then new_name else name), transform body)
          | Let (name, init, body) ->
              Let ((if expr.id = binder_id then new_name else name),
                   transform init, transform body)
        in
        { expr with node }
      in
      let transformed = transform expr in
      let after = resolve transformed in
      let conflicts =
        Int_map.fold
          (fun id binding acc ->
            if binding = Int_map.find id after then acc else id :: acc)
          before []
        |> List.sort Int.compare
      in
      if conflicts <> [] then Error (Scope_conflict conflicts)
      else
        let changed =
          Int_map.fold
            (fun id binding acc ->
              if binding = Some binder_id then id :: acc else acc)
            before [binder_id]
          |> List.sort Int.compare
        in
        Ok (transformed, changed)
