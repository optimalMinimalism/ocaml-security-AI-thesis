type span = { start : int; stop : int }

type associativity = Left | Right | Nonassoc

type operator = {
  symbol : string;
  precedence : int;
  associativity : associativity;
}

type expression = { node : node; span : span }
and node =
  | Integer of string
  | Identifier of string
  | Binary of string * expression * expression

type error = { span : span option; message : string }

exception Parse_error of error

let fail_config message = raise (Parse_error { span = None; message })
let fail_at span message = raise (Parse_error { span = Some span; message })

let is_operator_char = function
  | '+' | '-' | '*' | '/' | '%' | '=' | '<' | '>' | '!'
  | '&' | '|' | '^' | '~' | '?' -> true
  | _ -> false

let is_letter = function
  | 'a' .. 'z' | 'A' .. 'Z' | '_' -> true
  | _ -> false

let is_digit = function '0' .. '9' -> true | _ -> false
let is_ident_char c = is_letter c || is_digit c
let is_space = function ' ' | '\t' | '\r' | '\n' -> true | _ -> false

let validate operators =
  let symbols = Hashtbl.create 16 in
  let precedences = Hashtbl.create 16 in
  List.iter
    (fun op ->
      if op.symbol = "" || not (String.for_all is_operator_char op.symbol) then
        fail_config (Printf.sprintf "Invalid operator symbol %S" op.symbol);
      if op.precedence < 0 then
        fail_config (Printf.sprintf "Negative precedence for %S" op.symbol);
      if Hashtbl.mem symbols op.symbol then
        fail_config (Printf.sprintf "Duplicate operator %S" op.symbol);
      Hashtbl.add symbols op.symbol ();
      match Hashtbl.find_opt precedences op.precedence with
      | Some assoc when assoc <> op.associativity ->
          fail_config
            (Printf.sprintf "Incompatible associativity at precedence %d" op.precedence)
      | Some _ -> ()
      | None -> Hashtbl.add precedences op.precedence op.associativity)
    operators;
  List.sort
    (fun a b -> compare (String.length b.symbol) (String.length a.symbol))
    operators

type token_kind =
  | TInt of string
  | TIdent of string
  | TOperator of operator
  | TLParen
  | TRParen
  | TEnd

type token = { kind : token_kind; location : span }

let lex operators text =
  let length = String.length text in
  let matches offset symbol =
    let n = String.length symbol in
    n <= length - offset && String.sub text offset n = symbol
  in
  let rec scan offset acc =
    if offset = length then
      List.rev ({ kind = TEnd; location = { start = length; stop = length } } :: acc)
    else if is_space text.[offset] then scan (offset + 1) acc
    else
      let emit kind stop =
        scan stop ({ kind; location = { start = offset; stop } } :: acc)
      in
      match text.[offset] with
      | '(' -> emit TLParen (offset + 1)
      | ')' -> emit TRParen (offset + 1)
      | c when is_letter c ->
          let stop = ref (offset + 1) in
          while !stop < length && is_ident_char text.[!stop] do incr stop done;
          emit (TIdent (String.sub text offset (!stop - offset))) !stop
      | c when is_digit c ->
          let stop = ref (offset + 1) in
          while !stop < length && is_digit text.[!stop] do incr stop done;
          emit (TInt (String.sub text offset (!stop - offset))) !stop
      | _ ->
          (match List.find_opt (fun op -> matches offset op.symbol) operators with
           | Some op -> emit (TOperator op) (offset + String.length op.symbol)
           | None ->
               fail_at { start = offset; stop = offset + 1 }
                 (Printf.sprintf "Unrecognized character %C" text.[offset]))
  in
  Array.of_list (scan 0 [])

let parse operators text =
  try
    let operators = validate operators in
    let tokens = lex operators text in
    let position = ref 0 in
    let current () = tokens.(!position) in
    let advance () = let token = current () in incr position; token in
    (* [min_prec] is inclusive. A strict lower bound avoids overflowing when
       the configured precedence is [max_int]. *)
    let rec expression min_prec strict =
      let left = atom () in
      continue left min_prec strict
    and continue left min_prec strict =
      match (current ()).kind with
      | TOperator op when op.precedence > min_prec ||
                          (not strict && op.precedence = min_prec) ->
          ignore (advance ());
          let right =
            expression op.precedence
              (match op.associativity with Right -> false | Left | Nonassoc -> true)
          in
          let combined = {
            node = Binary (op.symbol, left, right);
            span = { start = left.span.start; stop = right.span.stop };
          } in
          (match op.associativity, (current ()).kind with
           | Nonassoc, TOperator next when next.precedence = op.precedence ->
               fail_at (current ()).location
                 "Non-associative operators at the same precedence require parentheses"
           | _ -> ());
          continue combined min_prec strict
      | _ -> left
    and atom () =
      let token = current () in
      match token.kind with
      | TInt value ->
          ignore (advance ()); { node = Integer value; span = token.location }
      | TIdent name ->
          ignore (advance ()); { node = Identifier name; span = token.location }
      | TLParen ->
          ignore (advance ());
          let inner = expression 0 false in
          let closing = current () in
          (match closing.kind with
           | TRParen ->
               ignore (advance ());
               { inner with span = { start = token.location.start; stop = closing.location.stop } }
           | _ -> fail_at closing.location "Expected closing parenthesis")
      | TEnd -> fail_at token.location "Expected an operand at end of input"
      | TRParen -> fail_at token.location "Expected an operand before closing parenthesis"
      | TOperator _ -> fail_at token.location "Expected an operand, not an operator"
    in
    let result = expression 0 false in
    (match (current ()).kind with
     | TEnd -> Ok result
     | TRParen -> fail_at (current ()).location "Unexpected closing parenthesis"
     | _ -> fail_at (current ()).location "Unexpected trailing token")
  with Parse_error error -> Error error
