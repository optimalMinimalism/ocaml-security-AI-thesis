type dimension = { length : int; mass : int; time : int }

type checked_expression = {
  dimension : dimension;
  canonical : string;
}

type error_kind =
  | Syntax_error of string
  | Unknown_variable of string
  | Duplicate_variable of string
  | Incompatible_dimensions of dimension * dimension

type error = { offset : int; kind : error_kind }

exception Failure_at of error

let fail offset kind = raise (Failure_at { offset; kind })
let syntax offset message = fail offset (Syntax_error message)

let canonical d =
  Printf.sprintf "L^%d M^%d T^%d" d.length d.mass d.time

let zero = { length = 0; mass = 0; time = 0 }
let combine f a b =
  { length = f a.length b.length;
    mass = f a.mass b.mass;
    time = f a.time b.time }
let scale d n =
  { length = d.length * n; mass = d.mass * n; time = d.time * n }

type token_kind =
  | Var | Check | Name of string | Digits of string
  | Colon | Left_bracket | Right_bracket | Comma | Semicolon
  | Left_paren | Right_paren | Plus | Minus | Star | Slash | Caret
  | Eof

type token = { kind : token_kind; start : int }
type parser = {
  source : string;
  mutable cursor : int;
  mutable lookahead : token option;
  variables : (string, dimension) Hashtbl.t;
}

let is_digit c = c >= '0' && c <= '9'
let is_lower c = c >= 'a' && c <= 'z'
let is_name_char c = is_lower c || is_digit c || c = '_'
let is_space = function
  | ' ' | '\t' | '\r' | '\n' | '\012' | '\011' -> true
  | _ -> false

let lex p =
  let length = String.length p.source in
  while p.cursor < length && is_space p.source.[p.cursor] do
    p.cursor <- p.cursor + 1
  done;
  let start = p.cursor in
  if start = length then { kind = Eof; start }
  else
    let c = p.source.[start] in
    let scan predicate =
      while p.cursor < length && predicate p.source.[p.cursor] do
        p.cursor <- p.cursor + 1
      done;
      String.sub p.source start (p.cursor - start)
    in
    let kind =
      if is_lower c then
        match scan is_name_char with
        | "var" -> Var
        | "check" -> Check
        | name -> Name name
      else if is_digit c then Digits (scan is_digit)
      else begin
        p.cursor <- p.cursor + 1;
        match c with
        | ':' -> Colon | '[' -> Left_bracket | ']' -> Right_bracket
        | ',' -> Comma | ';' -> Semicolon
        | '(' -> Left_paren | ')' -> Right_paren
        | '+' -> Plus | '-' -> Minus | '*' -> Star
        | '/' -> Slash | '^' -> Caret
        | _ -> syntax start (Printf.sprintf "Carattere non valido: %C" c)
      end
    in
    { kind; start }

(* Il lookahead e' pigro: un errore successivo non nasconde quello corrente. *)
let peek p =
  match p.lookahead with
  | Some token -> token
  | None ->
      let token = lex p in
      p.lookahead <- Some token;
      token

let take p =
  let token = peek p in
  p.lookahead <- None;
  token

let expect p kind description =
  let token = peek p in
  if token.kind = kind then ignore (take p)
  else syntax token.start ("Atteso " ^ description)

let integer p =
  let first = peek p in
  let prefix =
    match first.kind with
    | Minus -> ignore (take p); "-"
    | Plus -> ignore (take p); ""
    | _ -> ""
  in
  let token = peek p in
  match token.kind with
  | Digits digits ->
      ignore (take p);
      (* Rimuove gli zeri iniziali prima della conversione. *)
      let index = ref 0 in
      while !index < String.length digits - 1 && digits.[!index] = '0' do
        incr index
      done;
      let digits = String.sub digits !index (String.length digits - !index) in
      (match int_of_string_opt (prefix ^ digits) with
       | Some n -> n
       | None -> syntax first.start "Intero fuori dall'intervallo int")
  | _ -> syntax token.start "Atteso un intero"

let rec expression p =
  let token = take p in
  match token.kind with
  | Digits _ -> zero
  | Name name ->
      (match Hashtbl.find_opt p.variables name with
       | Some dimension -> dimension
       | None -> fail token.start (Unknown_variable name))
  | Left_paren ->
      let left = expression p in
      let operator = take p in
      (match operator.kind with
       | Plus | Star | Slash ->
           let right = expression p in
           let dimension =
             match operator.kind with
             | Plus ->
                 if left <> right then
                   fail operator.start (Incompatible_dimensions (left, right));
                 left
             | Star -> combine ( + ) left right
             | Slash -> combine ( - ) left right
             | _ -> assert false
           in
           expect p Right_paren "')'";
           dimension
       | Caret ->
           let exponent = integer p in
           expect p Right_paren "')'";
           scale left exponent
       | _ -> syntax operator.start "Atteso '+', '*', '/' oppure '^'")
  | _ -> syntax token.start "Attesa un'espressione"

let declaration p =
  expect p Var "'var'";
  let token = take p in
  let name =
    match token.kind with
    | Name name -> name
    | _ -> syntax token.start "Atteso un nome di variabile"
  in
  if Hashtbl.mem p.variables name then
    fail token.start (Duplicate_variable name);
  expect p Colon "':'";
  expect p Left_bracket "'['";
  let length = integer p in
  expect p Comma "','";
  let mass = integer p in
  expect p Comma "','";
  let time = integer p in
  expect p Right_bracket "']'";
  expect p Semicolon "';'";
  Hashtbl.add p.variables name { length; mass; time }

let check source =
  let p = {
    source; cursor = 0; lookahead = None; variables = Hashtbl.create 16
  } in
  try
    while (peek p).kind = Var do declaration p done;
    let rec controls acc =
      let token = peek p in
      match token.kind with
      | Check ->
          ignore (take p);
          let dimension = expression p in
          expect p Semicolon "';'";
          controls ({ dimension; canonical = canonical dimension } :: acc)
      | Eof ->
          if acc = [] then syntax token.start "Atteso almeno un controllo 'check'";
          List.rev acc
      | _ -> syntax token.start "Atteso 'check' oppure fine del programma"
    in
    Ok (controls [])
  with Failure_at error -> Error error
