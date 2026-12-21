open Syntax

let type_error term message =
  Diagnostic.fail term.pos ("errore di tipizzazione: " ^ message)

let require term expected actual =
  if expected <> actual then
    type_error term
      (Printf.sprintf "tipo atteso %s; tipo ottenuto %s"
         (string_of_ty expected) (string_of_ty actual))

let rec infer environment term =
  match term.node with
  | Integer _ -> Int
  | Boolean _ -> Bool
  | Variable name ->
      (match List.assoc_opt name environment with
       | Some ty -> ty
       | None -> type_error term ("variabile non definita: " ^ name))
  | Function (name, parameter_ty, body) ->
      Arrow (parameter_ty, infer ((name, parameter_ty) :: environment) body)
  | Apply (fn, argument) ->
      let fn_ty = infer environment fn in
      let argument_ty = infer environment argument in
      (match fn_ty with
       | Arrow (input, output) ->
           require argument input argument_ty;
           output
       | _ ->
           type_error fn
             (Printf.sprintf
                "applicazione: atteso un tipo funzione A -> B; ottenuto %s; argomento di tipo %s"
                (string_of_ty fn_ty) (string_of_ty argument_ty)))
  | Let (name, value, body) ->
      let value_ty = infer environment value in
      infer ((name, value_ty) :: environment) body
  | If (condition, yes, no) ->
      require condition Bool (infer environment condition);
      let yes_ty = infer environment yes in
      let no_ty = infer environment no in
      if yes_ty <> no_ty then
        type_error no
          (Printf.sprintf "rami di if incompatibili: then ha tipo %s; else ha tipo %s"
             (string_of_ty yes_ty) (string_of_ty no_ty));
      yes_ty
  | Pair (left, right) ->
      let left_ty = infer environment left in
      let right_ty = infer environment right in
      Product (left_ty, right_ty)
  | First operand ->
      (match infer environment operand with
       | Product (left, _) -> left
       | actual ->
           type_error operand
             ("fst: atteso un prodotto A * B; ottenuto " ^ string_of_ty actual))
  | Second operand ->
      (match infer environment operand with
       | Product (_, right) -> right
       | actual ->
           type_error operand
             ("snd: atteso un prodotto A * B; ottenuto " ^ string_of_ty actual))
  | Inject_left (absent, value) ->
      Sum (infer environment value, absent)
  | Inject_right (absent, value) ->
      Sum (absent, infer environment value)
  | Case (scrutinee, left_name, left_body, right_name, right_body) ->
      (match infer environment scrutinee with
       | Sum (left_ty, right_ty) ->
           let left_result =
             infer ((left_name, left_ty) :: environment) left_body
           in
           let right_result =
             infer ((right_name, right_ty) :: environment) right_body
           in
           if left_result <> right_result then
             type_error right_body
               (Printf.sprintf
                  "rami di case incompatibili: inl ha tipo %s; inr ha tipo %s"
                  (string_of_ty left_result) (string_of_ty right_result));
           left_result
       | actual ->
           type_error scrutinee
             ("case: attesa una somma A + B; ottenuto " ^ string_of_ty actual))

let check_string source =
  let lexbuf = Lexing.from_string source in
  try
    let term = Parser.main Lexer.token lexbuf in
    Ok (string_of_ty (infer [] term))
  with
  | Diagnostic.Error (pos, message) ->
      Error (Diagnostic.format source pos message)
  | Parser.Error ->
      Error
        (Diagnostic.format source (Lexing.lexeme_start_p lexbuf)
           "errore di sintassi: token inatteso o termine incompleto")
