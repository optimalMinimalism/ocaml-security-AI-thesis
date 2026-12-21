open Ast

let error pos message = raise (Error (pos, message))
let show = string_of_type

let mismatch pos context expected actual =
  error pos (Printf.sprintf "%s: atteso %s, trovato %s" context (show expected) (show actual))

let rec infer env e =
  match e.node with
  | Int _ -> TInt
  | Bool _ -> TBool
  | Var name ->
      (match List.assoc_opt name env with
       | Some t -> t
       | None -> error e.pos (Printf.sprintf "variabile non definita %s" name))
  | Fun (name, arg, body) -> TArrow (arg, infer ((name, arg) :: env) body)
  | App (fn, arg) ->
      let ft = infer env fn in
      let at = infer env arg in
      (match ft with
       | TArrow (expected, result) ->
           if expected <> at then mismatch arg.pos "argomento dell'applicazione" expected at;
           result
       | _ -> error fn.pos (Printf.sprintf "applicazione: attesa una funzione, trovato %s; argomento di tipo %s" (show ft) (show at)))
  | Let (name, value, body) ->
      let t = infer env value in
      infer ((name, t) :: env) body
  | If (cond, yes, no) ->
      let ct = infer env cond in
      if ct <> TBool then mismatch cond.pos "condizione" TBool ct;
      let yt = infer env yes in
      let nt = infer env no in
      if yt <> nt then mismatch no.pos "rami di if" yt nt;
      yt
  | Pair (a, b) ->
      let at = infer env a in
      let bt = infer env b in
      TProduct (at, bt)
  | Fst value ->
      (match infer env value with
       | TProduct (a, _) -> a
       | t -> error value.pos (Printf.sprintf "fst: atteso un prodotto, trovato %s" (show t)))
  | Snd value ->
      (match infer env value with
       | TProduct (_, b) -> b
       | t -> error value.pos (Printf.sprintf "snd: atteso un prodotto, trovato %s" (show t)))
  | Inl (other, value) -> TSum (infer env value, other)
  | Inr (other, value) -> TSum (other, infer env value)
  | Case (subject, x, left, y, right) ->
      (match infer env subject with
       | TSum (a, b) ->
           let lt = infer ((x, a) :: env) left in
           let rt = infer ((y, b) :: env) right in
           if lt <> rt then mismatch right.pos "rami di case" lt rt;
           lt
       | t -> error subject.pos (Printf.sprintf "case: attesa una somma, trovato %s" (show t)))

let format_error pos message =
  Printf.sprintf "riga %d, colonna %d: %s"
    pos.Lexing.pos_lnum (pos.Lexing.pos_cnum - pos.Lexing.pos_bol + 1) message

let check_string source =
  let lexbuf = Lexing.from_string source in
  try
    let expr = Parser.program Lexer.token lexbuf in
    Ok (show (infer [] expr))
  with
  | Error (pos, message) -> Error (format_error pos message)
  | Parser.Error -> Error (format_error (Lexing.lexeme_start_p lexbuf) "errore di sintassi")
