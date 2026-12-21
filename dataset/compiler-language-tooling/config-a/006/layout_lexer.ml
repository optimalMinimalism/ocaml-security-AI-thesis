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
  let index = ref 0 in
  let line = ref 1 in
  let column = ref 1 in
  let levels = ref [0] in
  let tokens = ref [] in
  let position () : position = { line = !line; column = !column } in
  let emit kind position = tokens := { kind; position } :: !tokens in
  let fail message = raise (Lex_error { position = position (); message }) in
  let advance () = incr index; incr column in
  let at_newline () =
    !index < length &&
    (source.[!index] = '\n' ||
     (source.[!index] = '\r' && !index + 1 < length && source.[!index + 1] = '\n'))
  in
  let consume_newline () =
    if source.[!index] = '\r' then index := !index + 2 else incr index;
    incr line;
    column := 1
  in
  let scan_run predicate =
    let start = !index in
    while !index < length && predicate source.[!index] do advance () done;
    String.sub source start (!index - start)
  in
  try
    while !index < length do
      let indentation = ref 0 in
      while !index < length && source.[!index] = ' ' do
        incr indentation;
        advance ()
      done;
      if !index < length && source.[!index] = '\t' then fail "Tabulazione non ammessa";
      if !index = length then ()
      else if at_newline () then consume_newline ()
      else if source.[!index] = '#' then begin
        while !index < length && not (at_newline ()) do
          if source.[!index] = '\t' then fail "Tabulazione non ammessa";
          if source.[!index] = '\r' then fail "Carattere non valido";
          advance ()
        done;
        if !index < length then consume_newline ()
      end else begin
        let first = position () in
        let current = List.hd !levels in
        if !indentation > current then begin
          levels := !indentation :: !levels;
          emit INDENT first
        end else if !indentation < current then begin
          if not (List.mem !indentation !levels) then
            fail "Rientro di chiusura senza livello corrispondente";
          while List.hd !levels > !indentation do
            levels := List.tl !levels;
            emit DEDENT first
          done
        end;
        let scanning = ref true in
        while !scanning && !index < length && not (at_newline ()) do
          match source.[!index] with
          | ' ' -> advance ()
          | '\t' -> fail "Tabulazione non ammessa"
          | '#' ->
              while !index < length && not (at_newline ()) do
                if source.[!index] = '\t' then fail "Tabulazione non ammessa";
                if source.[!index] = '\r' then fail "Carattere non valido";
                advance ()
              done;
              scanning := false
          | ':' ->
              let pos = position () in
              advance ();
              emit COLON pos
          | c when is_letter c ->
              let pos = position () in
              let word = scan_run is_word_char in
              emit (WORD word) pos
          | c when is_digit c ->
              let pos = position () in
              let number = scan_run is_digit in
              emit (INT number) pos
          | _ -> fail "Carattere non valido"
        done;
        emit NEWLINE (position ());
        if !index < length then consume_newline ()
      end
    done;
    let final_position = position () in
    while List.hd !levels <> 0 do
      levels := List.tl !levels;
      emit DEDENT final_position
    done;
    emit EOF final_position;
    Ok (List.rev !tokens)
  with Lex_error error -> Error error
