type token_kind =
  | IDENT of string
  | INT of string
  | PLUS | MINUS | STAR | SLASH
  | LPAREN | RPAREN | LBRACE | RBRACE | COMMA | SEMICOLON
  | STRING_START
  | TEXT of string
  | INTERP_START
  | INTERP_END
  | STRING_END
  | EOF

type token = {
  kind : token_kind;
  start_offset : int;
  end_offset : int;
}

type diagnostic = {
  offset : int;
  reason : string;
}

exception Lexical_error of diagnostic

let is_digit = function '0' .. '9' -> true | _ -> false

let is_ident_start = function
  | 'a' .. 'z' | 'A' .. 'Z' | '_' -> true
  | _ -> false

let is_ident_continue c = is_ident_start c || is_digit c

let lex source =
  let length = String.length source in
  let position = ref 0 in
  let reversed = ref [] in
  let emit kind start_offset end_offset =
    reversed := { kind; start_offset; end_offset } :: !reversed
  in
  let fail offset reason = raise (Lexical_error { offset; reason }) in
  let consume_while predicate =
    let start = !position in
    while !position < length && predicate source.[!position] do
      incr position
    done;
    String.sub source start (!position - start)
  in
  let symbol kind =
    let start = !position in
    incr position;
    emit kind start !position
  in
  (* Each invocation owns one expression context. Nested strings create
     their own interpolation contexts, so their braces do not affect ours. *)
  let rec code interpolation_open brace_depth =
    if !position = length then
      match interpolation_open with
      | None -> ()
      | Some opening -> fail opening "Unterminated interpolation"
    else
      let start = !position in
      match source.[start] with
      | ' ' | '\t' | '\r' | '\n' ->
          incr position;
          code interpolation_open brace_depth
      | '"' ->
          string_literal ();
          code interpolation_open brace_depth
      | '{' ->
          symbol LBRACE;
          code interpolation_open (brace_depth + 1)
      | '}' ->
          (match interpolation_open with
           | Some _ when brace_depth = 0 -> symbol INTERP_END
           | _ ->
               symbol RBRACE;
               code interpolation_open (max 0 (brace_depth - 1)))
      | ('+' | '-' | '*' | '/' | '(' | ')' | ',' | ';') as c ->
          let kind = match c with
            | '+' -> PLUS | '-' -> MINUS | '*' -> STAR | '/' -> SLASH
            | '(' -> LPAREN | ')' -> RPAREN | ',' -> COMMA
            | _ -> SEMICOLON
          in
          symbol kind;
          code interpolation_open brace_depth
      | c when is_ident_start c ->
          let name = consume_while is_ident_continue in
          emit (IDENT name) start !position;
          code interpolation_open brace_depth
      | c when is_digit c ->
          let digits = consume_while is_digit in
          emit (INT digits) start !position;
          code interpolation_open brace_depth
      | c -> fail start (Printf.sprintf "Unexpected byte 0x%02X" (Char.code c))
  and string_literal () =
    let opening = !position in
    symbol STRING_START;
    let segment_start = ref !position in
    let buffer = Buffer.create 32 in
    let flush () =
      if !position > !segment_start then begin
        emit (TEXT (Buffer.contents buffer)) !segment_start !position;
        Buffer.clear buffer
      end
    in
    let rec text () =
      if !position = length then begin
        flush ();
        fail opening "Unterminated string"
      end;
      match source.[!position] with
      | '"' ->
          flush ();
          symbol STRING_END
      | '$' when !position + 1 < length && source.[!position + 1] = '{' ->
          flush ();
          let interpolation_open = !position in
          position := !position + 2;
          emit INTERP_START interpolation_open !position;
          code (Some interpolation_open) 0;
          segment_start := !position;
          text ()
      | '\\' ->
          let escape_start = !position in
          if escape_start + 1 = length then begin
            flush ();
            fail opening "Unterminated string (incomplete escape)"
          end;
          let decoded = match source.[escape_start + 1] with
            | '"' -> '"'
            | '\\' -> '\\'
            | 'n' -> '\n'
            | 't' -> '\t'
            | '$' -> '$'
            | c ->
                flush ();
                fail escape_start
                  (Printf.sprintf "Unknown escape \\%c" c)
          in
          Buffer.add_char buffer decoded;
          position := escape_start + 2;
          text ()
      | c ->
          Buffer.add_char buffer c;
          incr position;
          text ()
    in
    text ()
  in
  try
    code None 0;
    emit EOF length length;
    List.rev !reversed, None
  with Lexical_error diagnostic ->
    List.rev !reversed, Some diagnostic
