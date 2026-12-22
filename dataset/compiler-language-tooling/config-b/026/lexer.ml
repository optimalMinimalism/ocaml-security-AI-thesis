type token_kind =
  | IDENT of string
  | INT of string
  | PLUS | MINUS | STAR | SLASH
  | LPAREN | RPAREN | LBRACE | RBRACE | COMMA | SEMICOLON
  | STRING_START | TEXT of string | INTERP_START | INTERP_END | STRING_END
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

type string_state = {
  opening : int;
  mutable segment_start : int;
  text : Buffer.t;
}

type mode =
  | Code
  | Interpolation of int * int
  | Quoted of string_state

let is_letter = function
  | 'a' .. 'z' | 'A' .. 'Z' | '_' -> true
  | _ -> false

let is_digit = function '0' .. '9' -> true | _ -> false
let is_ident c = is_letter c || is_digit c

let lex source =
  let length = String.length source in
  let tokens = ref [] in
  let emit kind start_offset end_offset =
    tokens := { kind; start_offset; end_offset } :: !tokens
  in
  let fail offset reason =
    List.rev !tokens, Some { offset; reason }
  in
  let flush state stop =
    if Buffer.length state.text > 0 then begin
      emit (TEXT (Buffer.contents state.text)) state.segment_start stop;
      Buffer.clear state.text
    end;
    state.segment_start <- stop
  in
  let advance_while predicate start =
    let stop = ref start in
    while !stop < length && predicate source.[!stop] do
      incr stop
    done;
    !stop
  in
  let rec loop position modes =
    match modes with
    | [] -> assert false
    | Quoted state :: outer ->
        if position = length then begin
          flush state position;
          fail state.opening "Chaîne non terminée"
        end else begin
          match source.[position] with
          | '"' ->
              flush state position;
              emit STRING_END position (position + 1);
              loop (position + 1) outer
          | '$' when position + 1 < length && source.[position + 1] = '{' ->
              flush state position;
              emit INTERP_START position (position + 2);
              loop (position + 2) (Interpolation (position, 0) :: modes)
          | '\\' ->
              if position + 1 = length then begin
                flush state position;
                fail state.opening "Chaîne non terminée après une barre inverse"
              end else begin
                let decoded =
                  match source.[position + 1] with
                  | '"' -> Some '"'
                  | '\\' -> Some '\\'
                  | 'n' -> Some '\n'
                  | 't' -> Some '\t'
                  | '$' -> Some '$'
                  | _ -> None
                in
                match decoded with
                | Some c ->
                    Buffer.add_char state.text c;
                    loop (position + 2) modes
                | None ->
                    flush state position;
                    fail position "Séquence d'échappement inconnue"
              end
          | c ->
              Buffer.add_char state.text c;
              loop (position + 1) modes
        end
    | ((Code | Interpolation _) as mode) :: outer ->
        if position = length then begin
          match mode with
          | Code ->
              emit EOF position position;
              List.rev !tokens, None
          | Interpolation (opening, _) ->
              fail opening "Interpolation non terminée"
          | Quoted _ -> assert false
        end else begin
          let c = source.[position] in
          match c with
          | ' ' | '\t' | '\r' | '\n' -> loop (position + 1) modes
          | '"' ->
              emit STRING_START position (position + 1);
              let state = {
                opening = position;
                segment_start = position + 1;
                text = Buffer.create 32;
              } in
              loop (position + 1) (Quoted state :: modes)
          | '{' ->
              emit LBRACE position (position + 1);
              let next = match mode with
                | Interpolation (opening, depth) ->
                    Interpolation (opening, depth + 1) :: outer
                | _ -> modes
              in
              loop (position + 1) next
          | '}' ->
              begin match mode with
              | Interpolation (_, 0) ->
                  emit INTERP_END position (position + 1);
                  begin match outer with
                  | Quoted state :: _ -> state.segment_start <- position + 1
                  | _ -> assert false
                  end;
                  loop (position + 1) outer
              | Interpolation (opening, depth) ->
                  emit RBRACE position (position + 1);
                  loop (position + 1)
                    (Interpolation (opening, depth - 1) :: outer)
              | Code ->
                  emit RBRACE position (position + 1);
                  loop (position + 1) modes
              | Quoted _ -> assert false
              end
          | c when is_letter c ->
              let stop = advance_while is_ident (position + 1) in
              emit (IDENT (String.sub source position (stop - position))) position stop;
              loop stop modes
          | c when is_digit c ->
              let stop = advance_while is_digit (position + 1) in
              emit (INT (String.sub source position (stop - position))) position stop;
              loop stop modes
          | c ->
              let symbol = match c with
                | '+' -> Some PLUS | '-' -> Some MINUS
                | '*' -> Some STAR | '/' -> Some SLASH
                | '(' -> Some LPAREN | ')' -> Some RPAREN
                | ',' -> Some COMMA | ';' -> Some SEMICOLON
                | _ -> None
              in
              match symbol with
              | Some kind ->
                  emit kind position (position + 1);
                  loop (position + 1) modes
              | None ->
                  fail position (Printf.sprintf "Octet inattendu : 0x%02X" (Char.code c))
        end
  in
  loop 0 [Code]
