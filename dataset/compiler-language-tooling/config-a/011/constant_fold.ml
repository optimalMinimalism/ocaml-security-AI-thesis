type span = { start_offset : int; end_offset : int }

type expr = { span : span; desc : expr_desc }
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

type diagnostic = { span : span; message : string }
type result = { expr : expr; substitutions : int; diagnostics : diagnostic list }

let fold expr =
  let substitutions = ref 0 in
  let diagnostics = ref [] in
  let replace span desc =
    incr substitutions;
    { span; desc }
  in
  let rec visit (node : expr) =
    let binary left right rebuild reduce =
      let left = visit left in
      let right = visit right in
      match reduce left.desc right.desc with
      | Some desc -> replace node.span desc
      | None -> { node with desc = rebuild (left, right) }
    in
    let integer_op op left right =
      match left, right with
      | Int a, Int b -> Some (Int (op a b))
      | _ -> None
    in
    match node.desc with
    | Int _ | Bool _ | Var _ -> node
    | Add (a, b) -> binary a b (fun (x, y) -> Add (x, y)) (integer_op Int64.add)
    | Sub (a, b) -> binary a b (fun (x, y) -> Sub (x, y)) (integer_op Int64.sub)
    | Mul (a, b) -> binary a b (fun (x, y) -> Mul (x, y)) (integer_op Int64.mul)
    | Div (a, b) ->
        let a = visit a in
        let b = visit b in
        (match a.desc, b.desc with
         | _, Int 0L ->
             diagnostics := { span = node.span; message = "Divisione per zero" } :: !diagnostics;
             { node with desc = Div (a, b) }
         | Int x, Int y -> replace node.span (Int (Int64.div x y))
         | _ -> { node with desc = Div (a, b) })
    | Eq (a, b) ->
        binary a b (fun (x, y) -> Eq (x, y))
          (fun x y -> match x, y with
             | Int x, Int y -> Some (Bool (Int64.equal x y))
             | Bool x, Bool y -> Some (Bool (Bool.equal x y))
             | _ -> None)
    | Lt (a, b) ->
        binary a b (fun (x, y) -> Lt (x, y))
          (fun x y -> match x, y with
             | Int x, Int y -> Some (Bool (Int64.compare x y < 0))
             | _ -> None)
    | Not operand ->
        let operand = visit operand in
        (match operand.desc with
         | Bool value -> replace node.span (Bool (not value))
         | _ -> { node with desc = Not operand })
    | If (condition, yes, no) ->
        let condition = visit condition in
        (match condition.desc with
         | Bool value ->
             let chosen = visit (if value then yes else no) in
             replace node.span chosen.desc
         | _ ->
             let yes = visit yes in
             let no = visit no in
             { node with desc = If (condition, yes, no) })
  in
  let expr = visit expr in
  { expr; substitutions = !substitutions; diagnostics = List.rev !diagnostics }
