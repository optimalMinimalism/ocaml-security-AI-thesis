type token_kind =
  | IDENT of string
  | INT of string
  | PLUS | MINUS | STAR | SLASH
  | LPAREN | RPAREN | LBRACE | RBRACE | COMMA | SEMICOLON
  | STRING_START | TEXT of string | INTERP_START | INTERP_END | STRING_END
  | EOF

type token = { kind : token_kind; start_offset : int; end_offset : int }
type diagnostic = { offset : int; reason : string }

exception Lex_error of diagnostic

let lex source =
  let length = String.length source in
  let pos = ref 0 in
  let tokens = ref [] in
  let emit kind start_offset end_offset =
    tokens := { kind; start_offset; end_offset } :: !tokens
  in
  let fail offset reason = raise (Lex_error { offset; reason }) in
  let is_letter = function
    | 'a' .. 'z' | 'A' .. 'Z' | '_' -> true
    | _ -> false
  in
  let is_digit = function '0' .. '9' -> true | _ -> false in
  let rec expression interpolation =
    if !pos = length then
      match interpolation with
      | None -> emit EOF !pos !pos
      | Some (opening, _) -> fail opening "Interpolazione non terminata"
    else
      let start = !pos in
      match source.[!pos] with
      | ' ' | '\t' | '\n' | '\r' -> incr pos; expression interpolation
      | 'a' .. 'z' | 'A' .. 'Z' | '_' ->
          incr pos;
          while !pos < length && (is_letter source.[!pos] || is_digit source.[!pos]) do
            incr pos
          done;
          emit (IDENT (String.sub source start (!pos - start))) start !pos;
          expression interpolation
      | '0' .. '9' ->
          incr pos;
          while !pos < length && is_digit source.[!pos] do incr pos done;
          emit (INT (String.sub source start (!pos - start))) start !pos;
          expression interpolation
      | '"' ->
          incr pos;
          emit STRING_START start !pos;
          string_body start;
          expression interpolation
      | '{' ->
          incr pos;
          emit LBRACE start !pos;
          let next = match interpolation with
            | None -> None
            | Some (opening, depth) -> Some (opening, depth + 1)
          in
          expression next
      | '}' ->
          incr pos;
          (match interpolation with
           | Some (_, 0) -> emit INTERP_END start !pos
           | Some (opening, depth) ->
               emit RBRACE start !pos;
               expression (Some (opening, depth - 1))
           | None -> emit RBRACE start !pos; expression None)
      | c ->
          let kind = match c with
            | '+' -> PLUS | '-' -> MINUS | '*' -> STAR | '/' -> SLASH
            | '(' -> LPAREN | ')' -> RPAREN | ',' -> COMMA | ';' -> SEMICOLON
            | _ -> fail start "Carattere non valido"
          in
          incr pos;
          emit kind start !pos;
          expression interpolation
  and string_body opening =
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
        fail opening "Stringa non terminata"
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
            expression (Some (start, 0));
            segment_start := !pos;
            loop ()
        | '\\' ->
            let escape_start = !pos in
            if !pos + 1 = length then begin
              flush ();
              fail opening "Stringa non terminata"
            end;
            let decoded = match source.[!pos + 1] with
              | '"' -> '"' | '\\' -> '\\' | 'n' -> '\n' | 't' -> '\t' | '$' -> '$'
              | _ -> flush (); fail escape_start "Sequenza di escape sconosciuta"
            in
            Buffer.add_char buffer decoded;
            pos := !pos + 2;
            loop ()
        | c -> Buffer.add_char buffer c; incr pos; loop ()
    in
    loop ()
  in
  try expression None; (List.rev !tokens, None)
  with Lex_error diagnostic -> (List.rev !tokens, Some diagnostic)
