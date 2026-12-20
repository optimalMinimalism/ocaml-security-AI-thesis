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

let is_digit = function '0' .. '9' -> true | _ -> false
let is_word_char c = is_letter c || is_digit c

let lex source =
  let length = String.length source in
  let tokens = ref [] in
  let levels = ref [0] in
  let emit kind position =
    tokens := ({ kind; position } : token) :: !tokens
  in
  let fail position message =
    raise (Lex_error ({ position; message } : error))
  in
  let change_indent indentation position =
    match !levels with
    | current :: _ when indentation > current ->
        levels := indentation :: !levels;
        emit INDENT position
    | current :: _ when indentation = current -> ()
    | _ ->
        if not (List.mem indentation !levels) then
          fail position "Rientro di chiusura senza un livello precedente corrispondente";
        let rec close () =
          match !levels with
          | current :: rest when current > indentation ->
              levels := rest;
              emit DEDENT position;
              close ()
          | _ -> ()
        in
        close ()
  in
  let process_line line start finish =
    let position index = { line; column = index - start + 1 } in
    let check_comment index =
      for i = index to finish - 1 do
        if source.[i] = '\t' then
          fail (position i) "Tabulazione non ammessa"
      done
    in
    let rec leading i =
      if i < finish && source.[i] = ' ' then leading (i + 1)
      else i
    in
    let first = leading start in
    let significant = ref false in
    let rec scan i =
      if i < finish then
        match source.[i] with
        | ' ' -> scan (i + 1)
        | '\t' -> fail (position i) "Tabulazione non ammessa"
        | '#' -> check_comment (i + 1)
        | c ->
            let kind, next =
              if is_letter c then begin
                let j = ref (i + 1) in
                while !j < finish && is_word_char source.[!j] do
                  incr j
                done;
                WORD (String.sub source i (!j - i)), !j
              end else if is_digit c then begin
                let j = ref (i + 1) in
                while !j < finish && is_digit source.[!j] do
                  incr j
                done;
                INT (String.sub source i (!j - i)), !j
              end else if c = ':' then COLON, i + 1
              else fail (position i)
                  (Printf.sprintf "Carattere non ammesso: %C" c)
            in
            if not !significant then begin
              change_indent (first - start) (position i);
              significant := true
            end;
            emit kind (position i);
            scan next
    in
    scan first;
    if !significant then emit NEWLINE (position finish)
  in
  let rec lines line start =
    if start = length then { line; column = 1 }
    else begin
      let stop = ref start in
      while !stop < length && source.[!stop] <> '\n' do
        incr stop
      done;
      let has_lf = !stop < length in
      let finish =
        if has_lf && !stop > start && source.[!stop - 1] = '\r'
        then !stop - 1
        else !stop
      in
      process_line line start finish;
      if has_lf then lines (line + 1) (!stop + 1)
      else { line; column = length - start + 1 }
    end
  in
  try
    let eof_position = lines 1 0 in
    let rec close_all () =
      match !levels with
      | _ :: (_ :: _ as rest) ->
          levels := rest;
          emit DEDENT eof_position;
          close_all ()
      | _ -> ()
    in
    close_all ();
    emit EOF eof_position;
    Ok (List.rev !tokens)
  with Lex_error error -> Error error
