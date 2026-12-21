type associativity = Left | Right | Nonassoc

type operator = {
  symbol : string;
  precedence : int;
  associativity : associativity;
}

type span = { start : int; stop : int }

type ast = { node : node; span : span }
and node =
  | Integer of string
  | Identifier of string
  | Binary of string * ast * ast

type error = { span : span option; description : string }

type token_kind = Int of string | Ident of string | Op of operator | Lparen | Rparen | End

type token = { kind : token_kind; span : span }

exception Parse_error of error

let fail ?span description = raise (Parse_error { span; description })

let is_operator_char = function
  | '+' | '-' | '*' | '/' | '%' | '=' | '<' | '>' | '!'
  | '&' | '|' | '^' | '~' | '?' -> true
  | _ -> false

let is_digit c = c >= '0' && c <= '9'
let is_letter c = (c >= 'A' && c <= 'Z') || (c >= 'a' && c <= 'z')
let is_ident_start c = is_letter c || c = '_'
let is_ident_char c = is_ident_start c || is_digit c
let is_space = function ' ' | '\t' | '\r' | '\n' -> true | _ -> false

let validate operators =
  let symbols = Hashtbl.create 16 in
  let precedences = Hashtbl.create 16 in
  List.iter (fun op ->
    if op.symbol = "" || not (String.for_all is_operator_char op.symbol) then
      fail ("Invalid operator symbol: " ^ op.symbol);
    if op.precedence < 0 then fail ("Negative precedence for operator: " ^ op.symbol);
    if Hashtbl.mem symbols op.symbol then fail ("Duplicate operator: " ^ op.symbol);
    Hashtbl.add symbols op.symbol ();
    match Hashtbl.find_opt precedences op.precedence with
    | Some assoc when assoc <> op.associativity ->
        fail ("Incompatible associativity at precedence " ^ string_of_int op.precedence)
    | Some _ -> ()
    | None -> Hashtbl.add precedences op.precedence op.associativity
  ) operators;
  List.sort (fun a b -> compare (String.length b.symbol) (String.length a.symbol)) operators

let lex operators text =
  let length = String.length text in
  let matches i symbol =
    let n = String.length symbol in
    n <= length - i && String.sub text i n = symbol
  in
  let rec scan i acc =
    if i = length then
      List.rev ({ kind = End; span = { start = i; stop = i } } :: acc)
    else if is_space text.[i] then scan (i + 1) acc
    else
      let emit kind stop =
        scan stop ({ kind; span = { start = i; stop } } :: acc)
      in
      match text.[i] with
      | '(' -> emit Lparen (i + 1)
      | ')' -> emit Rparen (i + 1)
      | c when is_digit c ->
          let j = ref (i + 1) in
          while !j < length && is_digit text.[!j] do incr j done;
          emit (Int (String.sub text i (!j - i))) !j
      | c when is_ident_start c ->
          let j = ref (i + 1) in
          while !j < length && is_ident_char text.[!j] do incr j done;
          emit (Ident (String.sub text i (!j - i))) !j
      | _ ->
          match List.find_opt (fun op -> matches i op.symbol) operators with
          | Some op -> emit (Op op) (i + String.length op.symbol)
          | None -> fail ~span:{ start = i; stop = i + 1 } "Unrecognized character or operator"
  in
  Array.of_list (scan 0 [])

let parse operators text =
  try
    let operators = validate operators in
    let tokens = lex operators text in
    let pos = ref 0 in
    let current () = tokens.(!pos) in
    let advance () = let t = current () in incr pos; t in
    let rec expression min_precedence =
      let left = atom () in
      continue min_precedence left
    and atom () =
      let t = current () in
      match t.kind with
      | Int value -> ignore (advance ()); { node = Integer value; span = t.span }
      | Ident value -> ignore (advance ()); { node = Identifier value; span = t.span }
      | Lparen ->
          ignore (advance ());
          let inner = expression None in
          let closing = current () in
          (match closing.kind with
           | Rparen ->
               ignore (advance ());
               { inner with span = { start = t.span.start; stop = closing.span.stop } }
           | _ -> fail ~span:closing.span "Expected closing parenthesis")
      | _ -> fail ~span:t.span "Expected an operand"
    and continue min_precedence left =
      let t = current () in
      match t.kind with
      | Op op when (match min_precedence with None -> true | Some (p, inclusive) ->
          op.precedence > p || (inclusive && op.precedence = p)) ->
          ignore (advance ());
          let right = expression (Some (op.precedence, op.associativity = Right)) in
          let combined = {
            node = Binary (op.symbol, left, right);
            span = { start = left.span.start; stop = right.span.stop };
          } in
          (match op.associativity, (current ()).kind with
           | Nonassoc, Op next when next.precedence = op.precedence ->
               fail ~span:(current ()).span "Non-associative operators require parentheses"
           | _ -> continue min_precedence combined)
      | _ -> left
    in
    let result = expression None in
    let trailing = current () in
    (match trailing.kind with
     | End -> Ok result
     | _ -> fail ~span:trailing.span "Unexpected token after expression")
  with Parse_error error -> Error error
