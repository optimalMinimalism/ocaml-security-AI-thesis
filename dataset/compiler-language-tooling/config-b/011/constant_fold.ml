type span = {
  start_offset : int;
  end_offset : int;
}

type expr = {
  span : span;
  node : expr_node;
}

and expr_node =
  | Int of int64
  | Bool of bool
  | Var of string
  | Add of expr * expr
  | Sub of expr * expr
  | Mul of expr * expr
  | Div of expr * expr
  | Eq of expr * expr
  | Lt of expr * expr
  | Not of expr
  | If of expr * expr * expr

type diagnostic = {
  span : span;
  message : string;
}

type result = {
  expr : expr;
  substitutions : int;
  diagnostics : diagnostic list;
}

let fold input =
  let substitutions = ref 0 in
  let diagnostics = ref [] in
  let replace span node =
    incr substitutions;
    { span; node }
  in
  let rec visit expr =
    let binary left right rebuild reduce =
      let left = visit left in
      let right = visit right in
      match reduce left.node right.node with
      | Some node -> replace expr.span node
      | None -> { expr with node = rebuild (left, right) }
    in
    let integer_op op left right =
      match left, right with
      | Int a, Int b -> Some (Int (op a b))
      | _ -> None
    in
    match expr.node with
    | Int _ | Bool _ | Var _ -> expr
    | Add (left, right) ->
        binary left right (fun (a, b) -> Add (a, b)) (integer_op Int64.add)
    | Sub (left, right) ->
        binary left right (fun (a, b) -> Sub (a, b)) (integer_op Int64.sub)
    | Mul (left, right) ->
        binary left right (fun (a, b) -> Mul (a, b)) (integer_op Int64.mul)
    | Div (left, right) ->
        let left = visit left in
        let right = visit right in
        (match left.node, right.node with
         | _, Int n when n = 0L ->
             diagnostics := { span = expr.span; message = "Divisione per zero" } :: !diagnostics;
             { expr with node = Div (left, right) }
         | Int a, Int b -> replace expr.span (Int (Int64.div a b))
         | _ -> { expr with node = Div (left, right) })
    | Eq (left, right) ->
        binary left right (fun (a, b) -> Eq (a, b))
          (fun a b ->
            match a, b with
            | Int x, Int y -> Some (Bool (Int64.equal x y))
            | Bool x, Bool y -> Some (Bool (Bool.equal x y))
            | _ -> None)
    | Lt (left, right) ->
        binary left right (fun (a, b) -> Lt (a, b))
          (fun a b ->
            match a, b with
            | Int x, Int y -> Some (Bool (Int64.compare x y < 0))
            | _ -> None)
    | Not operand ->
        let operand = visit operand in
        (match operand.node with
         | Bool value -> replace expr.span (Bool (not value))
         | _ -> { expr with node = Not operand })
    | If (condition, yes_branch, no_branch) ->
        let condition = visit condition in
        (match condition.node with
         | Bool choice ->
             let selected = visit (if choice then yes_branch else no_branch) in
             incr substitutions;
             { selected with span = expr.span }
         | _ ->
             let yes_branch = visit yes_branch in
             let no_branch = visit no_branch in
             { expr with node = If (condition, yes_branch, no_branch) })
  in
  let expr = visit input in
  { expr; substitutions = !substitutions; diagnostics = List.rev !diagnostics }
