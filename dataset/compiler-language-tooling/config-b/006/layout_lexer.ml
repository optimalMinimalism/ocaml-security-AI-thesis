type position = { line : int; column : int }

type kind =
  | WORD of string
  | INT of string
  | COLON
  | NEWLINE
  | INDENT
  | DEDENT
  | EOF

type token = { kind : kind; position : position }
type error = { position : position; message : string }

exception Lex_error of error

let is_letter = function
  | 'a' .. 'z' | 'A' .. 'Z' | '_' -> true
  | _ -> false

let is_digit = function
  | '0' .. '9' -> true
  | _ -> false

let lex source =
  let length = String.length source in
  let index = ref 0 in
  let line = ref 1 in
  let column = ref 1 in
  let indents = ref [0] in
  let tokens = ref [] in
  let position () = { line = !line; column = !column } in
  let emit kind position = tokens := { kind; position } :: !tokens in
  let fail position message = raise (Lex_error { position; message }) in
  let advance () =
    incr index;
    incr column
  in
  let at_line_end () =
    !index >= length || source.[!index] = '\n'
    || (source.[!index] = '\r' && !index + 1 < length
        && source.[!index + 1] = '\n')
  in
  let consume_line_end () =
    if !index < length then begin
      if source.[!index] = '\r' then index := !index + 2
      else incr index;
      incr line;
      column := 1
    end
  in
  let check_character () =
    match source.[!index] with
    | '\t' -> fail (position ()) "Tabulazione non ammessa"
    | '\r' -> fail (position ()) "Carattere non valido"
    | _ -> ()
  in
  let skip_comment () =
    while not (at_line_end ()) do
      check_character ();
      advance ()
    done
  in
  let update_indent width pos =
    match !indents with
    | current :: _ when width > current ->
        indents := width :: !indents;
        emit INDENT pos
    | current :: _ when width < current ->
        if not (List.mem width !indents) then
          fail pos "Rientro di chiusura senza livello corrispondente";
        while List.hd !indents > width do
          indents := List.tl !indents;
          emit DEDENT pos
        done
    | _ -> ()
  in
  try
    while !index < length do
      let indentation = ref 0 in
      while !index < length && source.[!index] = ' ' do
        incr indentation;
        advance ()
      done;
      if at_line_end () then
        consume_line_end ()
      else if source.[!index] = '#' then begin
        skip_comment ();
        consume_line_end ()
      end else begin
        let first = position () in
        check_character ();
        let c = source.[!index] in
        if not (is_letter c || is_digit c || c = ':') then
          fail first "Carattere non valido";
        update_indent !indentation first;
        while not (at_line_end ()) && source.[!index] <> '#' do
          let pos = position () in
          let c = source.[!index] in
          if c = ' ' then advance ()
          else if is_letter c then begin
            let start = !index in
            advance ();
            while !index < length
                  && (is_letter source.[!index] || is_digit source.[!index]) do
              advance ()
            done;
            emit (WORD (String.sub source start (!index - start))) pos
          end else if is_digit c then begin
            let start = !index in
            advance ();
            while !index < length && is_digit source.[!index] do
              advance ()
            done;
            emit (INT (String.sub source start (!index - start))) pos
          end else if c = ':' then begin
            advance ();
            emit COLON pos
          end else begin
            check_character ();
            fail pos "Carattere non valido"
          end
        done;
        if !index < length && source.[!index] = '#' then skip_comment ();
        emit NEWLINE (position ());
        consume_line_end ()
      end
    done;
    let final_position = position () in
    while List.length !indents > 1 do
      indents := List.tl !indents;
      emit DEDENT final_position
    done;
    emit EOF final_position;
    Ok (List.rev !tokens)
  with Lex_error error -> Error error
