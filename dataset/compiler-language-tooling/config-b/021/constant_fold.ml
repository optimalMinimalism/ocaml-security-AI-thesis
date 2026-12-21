type span = { start_offset : int; end_offset : int }

type expr = { span : span; node : node }
and node =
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

type result = {
  ast : expr;
  replacements : int;
  diagnostics : diagnostic list;
}

let fold (input : expr) : result =
  let replacements = ref 0 in
  let diagnostics = ref [] in
  let replace (original : expr) node : expr =
    incr replacements;
    { span = original.span; node }
  in
  let rec visit (e : expr) : expr =
    match e.node with
    | Int _ | Bool _ | Var _ -> e
    | Add (left, right) -> arithmetic e left right Int64.add (fun a b -> Add (a, b))
    | Sub (left, right) -> arithmetic e left right Int64.sub (fun a b -> Sub (a, b))
    | Mul (left, right) -> arithmetic e left right Int64.mul (fun a b -> Mul (a, b))
    | Div (left, right) ->
        let left = visit left in
        let right = visit right in
        (match left.node, right.node with
         | _, Int 0L ->
             diagnostics :=
               { span = e.span; message = "Divisione per zero" } :: !diagnostics;
             { e with node = Div (left, right) }
         | Int a, Int b -> replace e (Int (Int64.div a b))
         | _ -> { e with node = Div (left, right) })
    | Eq (left, right) ->
        let left = visit left in
        let right = visit right in
        (match left.node, right.node with
         | Int a, Int b -> replace e (Bool (Int64.equal a b))
         | Bool a, Bool b -> replace e (Bool (Bool.equal a b))
         | _ -> { e with node = Eq (left, right) })
    | Lt (left, right) ->
        let left = visit left in
        let right = visit right in
        (match left.node, right.node with
         | Int a, Int b -> replace e (Bool (Int64.compare a b < 0))
         | _ -> { e with node = Lt (left, right) })
    | Not operand ->
        let operand = visit operand in
        (match operand.node with
         | Bool value -> replace e (Bool (not value))
         | _ -> { e with node = Not operand })
    | If (condition, yes, no) ->
        let condition = visit condition in
        (match condition.node with
         | Bool value ->
             let selected = visit (if value then yes else no) in
             replace e selected.node
         | _ ->
             let yes = visit yes in
             let no = visit no in
             { e with node = If (condition, yes, no) })
  and arithmetic e left right operation constructor =
    let left = visit left in
    let right = visit right in
    match left.node, right.node with
    | Int a, Int b -> replace e (Int (operation a b))
    | _ -> { e with node = constructor left right }
  in
  let ast = visit input in
  { ast; replacements = !replacements; diagnostics = List.rev !diagnostics }
