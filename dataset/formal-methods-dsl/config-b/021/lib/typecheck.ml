open Ast

let fail term message =
  Diagnostic.raise_at term.pos ("errore di tipizzazione: " ^ message)

let require term context expected actual =
  if expected <> actual then
    fail term
      (Printf.sprintf "%s: atteso %s, trovato %s"
         context (string_of_ty expected) (string_of_ty actual))

let rec infer env term =
  match term.node with
  | Integer _ -> Int
  | Boolean _ -> Bool
  | Variable name ->
      (match List.assoc_opt name env with
       | Some ty -> ty
       | None -> fail term (Printf.sprintf "variabile non definita %S" name))
  | Lambda (name, ty, body) ->
      Arrow (ty, infer ((name, ty) :: env) body)
  | Apply (fn, arg) ->
      let fn_ty = infer env fn in
      (match fn_ty with
       | Arrow (domain, codomain) ->
           let arg_ty = infer env arg in
           require arg "argomento dell'applicazione" domain arg_ty;
           codomain
       | other ->
           fail fn
             (Printf.sprintf "applicazione: atteso un tipo A -> B, trovato %s"
                (string_of_ty other)))
  | Let (name, value, body) ->
      let ty = infer env value in
      infer ((name, ty) :: env) body
  | If (condition, yes, no) ->
      let condition_ty = infer env condition in
      require condition "condizione di if" Bool condition_ty;
      let yes_ty = infer env yes in
      let no_ty = infer env no in
      require no "rami di if incompatibili" yes_ty no_ty;
      yes_ty
  | Pair (a, b) ->
      let a_ty = infer env a in
      let b_ty = infer env b in
      Product (a_ty, b_ty)
  | Fst e ->
      (match infer env e with
       | Product (a, _) -> a
       | other ->
           fail e
             (Printf.sprintf "fst: atteso un prodotto A * B, trovato %s"
                (string_of_ty other)))
  | Snd e ->
      (match infer env e with
       | Product (_, b) -> b
       | other ->
           fail e
             (Printf.sprintf "snd: atteso un prodotto A * B, trovato %s"
                (string_of_ty other)))
  | Inl (absent, e) -> Sum (infer env e, absent)
  | Inr (absent, e) -> Sum (absent, infer env e)
  | Case (scrutinee, x, left, y, right) ->
      (match infer env scrutinee with
       | Sum (a, b) ->
           let left_ty = infer ((x, a) :: env) left in
           let right_ty = infer ((y, b) :: env) right in
           require right "rami di case incompatibili" left_ty right_ty;
           left_ty
       | other ->
           fail scrutinee
             (Printf.sprintf "case: attesa una somma A + B, trovato %s"
                (string_of_ty other)))

let check_string source =
  let lexbuf = Lexing.from_string source in
  try
    let term = Parser.main Lexer.token lexbuf in
    Ok (string_of_ty (infer [] term))
  with
  | Diagnostic.Error (pos, message) ->
      Error (Diagnostic.render source pos message)
  | Parser.Error ->
      let text = Lexing.lexeme lexbuf in
      let message =
        if text = "" then "errore di sintassi: fine del file inattesa"
        else Printf.sprintf "errore di sintassi presso %S" text
      in
      Error (Diagnostic.render source (Lexing.lexeme_start_p lexbuf) message)
