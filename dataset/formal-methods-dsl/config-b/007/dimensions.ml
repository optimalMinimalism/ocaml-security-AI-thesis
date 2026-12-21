type dimension = {
  length : int;
  mass : int;
  time : int;
}

type checked_expression = {
  dimension : dimension;
  canonical : string;
}

type error = {
  offset : int;
  message : string;
}

type token_kind =
  | Var | Check | Name of string | Digits of string
  | Colon | Lbracket | Rbracket | Comma | Semicolon
  | Lparen | Rparen | Plus | Minus | Star | Slash | Caret | End

type token = { kind : token_kind; offset : int }

type parser = {
  source : string;
  mutable cursor : int;
  mutable lookahead : token option;
  variables : (string, dimension) Hashtbl.t;
}

exception Error of error

let fail offset message = raise (Error { offset; message })

let is_space = function
  | ' ' | '\t' | '\n' | '\r' | '\012' | '\011' -> true
  | _ -> false

let is_digit c = c >= '0' && c <= '9'
let is_lower c = c >= 'a' && c <= 'z'
let is_name_char c = is_lower c || is_digit c || c = '_'

let next_token p =
  let s = p.source in
  let n = String.length s in
  while p.cursor < n && is_space s.[p.cursor] do
    p.cursor <- p.cursor + 1
  done;
  let start = p.cursor in
  if start = n then { kind = End; offset = start }
  else begin
    let c = s.[start] in
    p.cursor <- start + 1;
    let kind =
      match c with
      | ':' -> Colon | '[' -> Lbracket | ']' -> Rbracket
      | ',' -> Comma | ';' -> Semicolon | '(' -> Lparen
      | ')' -> Rparen | '+' -> Plus | '-' -> Minus
      | '*' -> Star | '/' -> Slash | '^' -> Caret
      | c when is_lower c ->
          while p.cursor < n && is_name_char s.[p.cursor] do
            p.cursor <- p.cursor + 1
          done;
          let text = String.sub s start (p.cursor - start) in
          if text = "var" then Var
          else if text = "check" then Check
          else Name text
      | c when is_digit c ->
          while p.cursor < n && is_digit s.[p.cursor] do
            p.cursor <- p.cursor + 1
          done;
          Digits (String.sub s start (p.cursor - start))
      | _ -> fail start "Carattere non valido"
    in
    { kind; offset = start }
  end

let peek p =
  match p.lookahead with
  | Some token -> token
  | None ->
      let token = next_token p in
      p.lookahead <- Some token;
      token

let take p =
  let token = peek p in
  p.lookahead <- None;
  token

let expect p kind description =
  let token = peek p in
  if token.kind = kind then ignore (take p)
  else fail token.offset ("Atteso " ^ description)

let parse_integer p =
  let first = peek p in
  let sign =
    match first.kind with
    | Minus -> ignore (take p); "-"
    | Plus -> ignore (take p); "+"
    | _ -> ""
  in
  let token = peek p in
  match token.kind with
  | Digits digits ->
      ignore (take p);
      (match int_of_string_opt (sign ^ digits) with
       | Some value -> value
       | None -> fail first.offset "Intero fuori intervallo")
  | _ -> fail token.offset "Atteso un intero"

let zero = { length = 0; mass = 0; time = 0 }

let combine op a b =
  { length = op a.length b.length;
    mass = op a.mass b.mass;
    time = op a.time b.time }

let scale n d =
  { length = n * d.length; mass = n * d.mass; time = n * d.time }

let rec expression p =
  let token = take p in
  match token.kind with
  | Digits _ -> zero
  | Name name ->
      (match Hashtbl.find_opt p.variables name with
       | Some dimension -> dimension
       | None -> fail token.offset ("Variabile sconosciuta: " ^ name))
  | Lparen ->
      let left = expression p in
      let operator = take p in
      (match operator.kind with
       | Plus | Star | Slash ->
           let right = expression p in
           expect p Rparen "')'";
           (match operator.kind with
            | Plus ->
                if left <> right then
                  fail operator.offset "Dimensioni incompatibili per la somma";
                left
            | Star -> combine ( + ) left right
            | Slash -> combine ( - ) left right
            | _ -> assert false)
       | Caret ->
           let exponent = parse_integer p in
           expect p Rparen "')'";
           scale exponent left
       | _ -> fail operator.offset "Atteso un operatore")
  | _ -> fail token.offset "Attesa un'espressione"

let declaration p =
  expect p Var "'var'";
  let token = take p in
  let name =
    match token.kind with
    | Name name -> name
    | _ -> fail token.offset "Atteso un nome di variabile"
  in
  if Hashtbl.mem p.variables name then
    fail token.offset ("Dichiarazione duplicata: " ^ name);
  expect p Colon "':'";
  expect p Lbracket "'['";
  let length = parse_integer p in
  expect p Comma "','";
  let mass = parse_integer p in
  expect p Comma "','";
  let time = parse_integer p in
  expect p Rbracket "']'";
  expect p Semicolon "';'";
  Hashtbl.add p.variables name { length; mass; time }

let canonical d =
  Printf.sprintf "L^%d M^%d T^%d" d.length d.mass d.time

let check source =
  let p = { source; cursor = 0; lookahead = None; variables = Hashtbl.create 16 } in
  try
    while (peek p).kind = Var do declaration p done;
    let rec checks acc =
      let token = peek p in
      match token.kind with
      | Check ->
          ignore (take p);
          let dimension = expression p in
          expect p Semicolon "';'";
          let item = { dimension; canonical = canonical dimension } in
          checks (item :: acc)
      | End when acc <> [] -> List.rev acc
      | _ -> fail token.offset "Atteso 'check'"
    in
    Ok (checks [])
  with Error error -> Error error
