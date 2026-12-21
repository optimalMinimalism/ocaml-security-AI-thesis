type token_kind =
  | IDENT of string
  | INT of string
  | PLUS | MINUS | STAR | SLASH
  | LPAREN | RPAREN | LBRACE | RBRACE | COMMA | SEMICOLON
  | STRING_START | TEXT of string | INTERP_START | INTERP_END | STRING_END
  | EOF

type token = { kind : token_kind; start_offset : int; end_offset : int }
type diagnostic = { offset : int; message : string }

exception Lex_error of diagnostic

let is_letter = function
  | 'a' .. 'z' | 'A' .. 'Z' | '_' -> true
  | _ -> false

let is_digit = function '0' .. '9' -> true | _ -> false
let is_ident_char c = is_letter c || is_digit c
let is_space = function ' ' | '\t' | '\n' | '\r' -> true | _ -> false

let lex source =
  let length = String.length source in
  let pos = ref 0 in
  let tokens = ref [] in
  let emit kind start_offset end_offset =
    tokens := { kind; start_offset; end_offset } :: !tokens
  in
  let fail offset message = raise (Lex_error { offset; message }) in
  let rec expression interpolation braces =
    if !pos = length then
      match braces, interpolation with
      | opening :: _, _ -> fail opening "Unclosed brace"
      | [], Some opening -> fail opening "Unclosed interpolation"
      | [], None -> emit EOF !pos !pos
    else
      let start = !pos in
      let c = source.[start] in
      if is_space c then (incr pos; expression interpolation braces)
      else if is_letter c then begin
        incr pos;
        while !pos < length && is_ident_char source.[!pos] do incr pos done;
        emit (IDENT (String.sub source start (!pos - start))) start !pos;
        expression interpolation braces
      end else if is_digit c then begin
        incr pos;
        while !pos < length && is_digit source.[!pos] do incr pos done;
        emit (INT (String.sub source start (!pos - start))) start !pos;
        expression interpolation braces
      end else
        match c with
        | '"' ->
            incr pos;
            emit STRING_START start !pos;
            string_literal start;
            expression interpolation braces
        | '{' ->
            incr pos;
            emit LBRACE start !pos;
            let braces = match interpolation with Some _ -> start :: braces | None -> braces in
            expression interpolation braces
        | '}' ->
            incr pos;
            (match interpolation, braces with
             | Some _, [] -> emit INTERP_END start !pos
             | Some _, _ :: rest ->
                 emit RBRACE start !pos;
                 expression interpolation rest
             | None, _ ->
                 emit RBRACE start !pos;
                 expression interpolation braces)
        | '+' | '-' | '*' | '/' | '(' | ')' | ',' | ';' ->
            incr pos;
            let kind = match c with
              | '+' -> PLUS | '-' -> MINUS | '*' -> STAR | '/' -> SLASH
              | '(' -> LPAREN | ')' -> RPAREN | ',' -> COMMA
              | ';' -> SEMICOLON | _ -> assert false
            in
            emit kind start !pos;
            expression interpolation braces
        | _ -> fail start (Printf.sprintf "Unexpected byte 0x%02X" (Char.code c))
  and string_literal opening =
    let segment_start = ref !pos in
    let buffer = Buffer.create 32 in
    let flush () =
      if !pos > !segment_start then begin
        emit (TEXT (Buffer.contents buffer)) !segment_start !pos;
        Buffer.clear buffer
      end
    in
    let rec loop () =
      if !pos = length then begin
        flush ();
        fail opening "Unclosed string"
      end else
        match source.[!pos] with
        | '"' ->
            flush ();
            let start = !pos in
            incr pos;
            emit STRING_END start !pos
        | '$' when !pos + 1 < length && source.[!pos + 1] = '{' ->
            flush ();
            let start = !pos in
            pos := !pos + 2;
            emit INTERP_START start !pos;
            expression (Some start) [];
            segment_start := !pos;
            loop ()
        | '\\' ->
            let escape_start = !pos in
            if !pos + 1 = length then begin
              flush ();
              fail escape_start "Incomplete escape"
            end;
            let decoded = match source.[!pos + 1] with
              | '"' -> '"' | '\\' -> '\\' | 'n' -> '\n'
              | 't' -> '\t' | '$' -> '$'
              | _ ->
                  flush ();
                  fail escape_start "Unknown escape"
            in
            Buffer.add_char buffer decoded;
            pos := !pos + 2;
            loop ()
        | c ->
            Buffer.add_char buffer c;
            incr pos;
            loop ()
    in
    loop ()
  in
  try
    expression None [];
    (List.rev !tokens, None)
  with Lex_error diagnostic ->
    (List.rev !tokens, Some diagnostic)
