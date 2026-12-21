type span = {
  start_offset : int;
  end_offset : int;
}

type expr = {
  span : span;
  desc : expr_desc;
}
and expr_desc =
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
  ast : expr;
  substitutions : int;
  diagnostics : diagnostic list;
}

let fold (root : expr) : result =
  let substitutions = ref 0 in
  let diagnostics = ref [] in
  let replace (original : expr) desc : expr =
    incr substitutions;
    { span = original.span; desc }
  in
  let integer_operation operation left right =
    match left, right with
    | Int a, Int b -> Some (Int (operation a b))
    | _ -> None
  in
  let rec visit (node : expr) : expr =
    match node.desc with
    | Int _ | Bool _ | Var _ -> node
    | Add (left, right) ->
        binary node left right
          (fun a b -> Add (a, b))
          (integer_operation Int64.add)
    | Sub (left, right) ->
        binary node left right
          (fun a b -> Sub (a, b))
          (integer_operation Int64.sub)
    | Mul (left, right) ->
        binary node left right
          (fun a b -> Mul (a, b))
          (integer_operation Int64.mul)
    | Div (left, right) ->
        binary node left right
          (fun a b -> Div (a, b))
          (fun a b ->
            match b with
            | Int 0L ->
                diagnostics :=
                  { span = node.span; message = "Divisione per zero" }
                  :: !diagnostics;
                None
            | _ -> integer_operation Int64.div a b)
    | Eq (left, right) ->
        binary node left right
          (fun a b -> Eq (a, b))
          (fun a b ->
            match a, b with
            | Int x, Int y -> Some (Bool (Int64.equal x y))
            | Bool x, Bool y -> Some (Bool (Bool.equal x y))
            | _ -> None)
    | Lt (left, right) ->
        binary node left right
          (fun a b -> Lt (a, b))
          (fun a b ->
            match a, b with
            | Int x, Int y -> Some (Bool (Int64.compare x y < 0))
            | _ -> None)
    | Not operand ->
        let operand = visit operand in
        (match operand.desc with
         | Bool value -> replace node (Bool (not value))
         | _ -> { node with desc = Not operand })
    | If (condition, then_branch, else_branch) ->
        let condition = visit condition in
        (match condition.desc with
         | Bool choice ->
             let selected =
               visit (if choice then then_branch else else_branch)
             in
             replace node selected.desc
         | _ ->
             let then_branch = visit then_branch in
             let else_branch = visit else_branch in
             { node with desc = If (condition, then_branch, else_branch) })
  and binary original left right rebuild evaluate =
    let left = visit left in
    let right = visit right in
    match evaluate left.desc right.desc with
    | Some desc -> replace original desc
    | None -> { original with desc = rebuild left right }
  in
  let ast = visit root in
  {
    ast;
    substitutions = !substitutions;
    diagnostics = List.rev !diagnostics;
  }
