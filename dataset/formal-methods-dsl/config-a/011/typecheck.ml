open Ast

exception Type_error of position * string

let rec format_type context ty =
  let precedence, text =
    match ty with
    | Int -> 4, "Int"
    | Bool -> 4, "Bool"
    | Arrow (a, b) -> 1, format_type 2 a ^ " -> " ^ format_type 1 b
    | Sum (a, b) -> 2, format_type 2 a ^ " + " ^ format_type 3 b
    | Product (a, b) -> 3, format_type 3 a ^ " * " ^ format_type 4 b
  in
  if precedence < context then "(" ^ text ^ ")" else text

let show ty = format_type 0 ty
let error pos message = raise (Type_error (pos, message))
let mismatch pos context expected actual =
  error pos (Printf.sprintf "%s: atteso %s, trovato %s" context (show expected) (show actual))

let rec infer env e =
  match e.node with
  | Integer -> Int
  | Boolean -> Bool
  | Variable x ->
      (match List.assoc_opt x env with
       | Some ty -> ty
       | None -> error e.pos ("variabile non definita: " ^ x))
  | Function (x, ty, body) -> Arrow (ty, infer ((x, ty) :: env) body)
  | Apply (f, arg) ->
      let ft = infer env f in
      let at = infer env arg in
      (match ft with
       | Arrow (domain, result) ->
           if domain <> at then mismatch arg.pos "argomento" domain at;
           result
       | _ -> error f.pos (Printf.sprintf "applicazione: attesa una funzione, trovato %s; argomento di tipo %s" (show ft) (show at)))
  | Let (x, value, body) ->
      let ty = infer env value in
      infer ((x, ty) :: env) body
  | If (condition, yes, no) ->
      let ct = infer env condition in
      if ct <> Bool then mismatch condition.pos "condizione" Bool ct;
      let yt = infer env yes in
      let nt = infer env no in
      if yt <> nt then mismatch no.pos "rami di if" yt nt;
      yt
  | Pair (a, b) ->
      let at = infer env a in
      let bt = infer env b in
      Product (at, bt)
  | Fst value ->
      (match infer env value with
       | Product (a, _) -> a
       | ty -> error value.pos (Printf.sprintf "fst: atteso un prodotto, trovato %s" (show ty)))
  | Snd value ->
      (match infer env value with
       | Product (_, b) -> b
       | ty -> error value.pos (Printf.sprintf "snd: atteso un prodotto, trovato %s" (show ty)))
  | Inl (right, value) -> Sum (infer env value, right)
  | Inr (left, value) -> Sum (left, infer env value)
  | Case (value, x, left, y, right) ->
      (match infer env value with
       | Sum (a, b) ->
           let lt = infer ((x, a) :: env) left in
           let rt = infer ((y, b) :: env) right in
           if lt <> rt then mismatch right.pos "rami di case" lt rt;
           lt
       | ty -> error value.pos (Printf.sprintf "case: attesa una somma, trovato %s" (show ty)))

let diagnostic kind pos message =
  Printf.sprintf "%s alla riga %d, colonna %d: %s" kind pos.line pos.column message

let check_string source =
  let lexbuf = Lexing.from_string source in
  try
    let term = Parser.program Lexer.token lexbuf in
    Ok (show (infer [] term))
  with
  | Lexer.Error (pos, message) -> Error (diagnostic "Errore di sintassi" pos message)
  | Parser.Error ->
      Error (diagnostic "Errore di sintassi" (Ast.position (Lexing.lexeme_start_p lexbuf)) "termine non valido")
  | Type_error (pos, message) -> Error (diagnostic "Errore di tipizzazione" pos message)
