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
  let tokens : token list ref = ref [] in
  let levels = ref [0] in
  let emit kind position = tokens := { kind; position } :: !tokens in
  let fail position message = raise (Lex_error { position; message }) in
  let adjust indentation position =
    match !levels with
    | top :: _ when indentation > top ->
        levels := indentation :: !levels;
        emit INDENT position
    | top :: _ when indentation = top -> ()
    | _ ->
        if not (List.mem indentation !levels) then
          fail position "Rientro di chiusura senza un livello precedente corrispondente";
        let rec close () =
          match !levels with
          | top :: rest when top > indentation ->
              levels := rest;
              emit DEDENT position;
              close ()
          | _ -> ()
        in
        close ()
  in
  let process_line start stop line =
    let position i = { line; column = i - start + 1 } in
    let rec leading i =
      if i < stop && source.[i] = ' ' then leading (i + 1) else i
    in
    let rec word_end i =
      if i < stop && is_word_char source.[i] then word_end (i + 1) else i
    in
    let rec int_end i =
      if i < stop && is_digit source.[i] then int_end (i + 1) else i
    in
    let rec comment i =
      if i < stop then begin
        if source.[i] = '\t' then
          fail (position i) "Tabulazione non ammessa";
        comment (i + 1)
      end
    in
    let rec scan i =
      if i < stop then
        match source.[i] with
        | ' ' -> scan (i + 1)
        | '\t' -> fail (position i) "Tabulazione non ammessa"
        | '#' -> comment (i + 1)
        | ':' -> emit COLON (position i); scan (i + 1)
        | c when is_letter c ->
            let next = word_end (i + 1) in
            emit (WORD (String.sub source i (next - i))) (position i);
            scan next
        | c when is_digit c ->
            let next = int_end (i + 1) in
            emit (INT (String.sub source i (next - i))) (position i);
            scan next
        | c ->
            fail (position i)
              (Printf.sprintf "Carattere non ammesso: %C" c)
    in
    let first = leading start in
    if first < stop then
      match source.[first] with
      | '#' -> comment (first + 1)
      | '\t' -> fail (position first) "Tabulazione non ammessa"
      | c when is_letter c || is_digit c || c = ':' ->
          adjust (first - start) (position first);
          scan first;
          emit NEWLINE (position stop)
      | c ->
          fail (position first)
            (Printf.sprintf "Carattere non ammesso: %C" c)
  in
  let rec find_lf i =
    if i = length || source.[i] = '\n' then i else find_lf (i + 1)
  in
  let rec lines start line =
    if start = length then { line; column = 1 }
    else
      let ending = find_lf start in
      let has_lf = ending < length in
      let stop =
        if has_lf && ending > start && source.[ending - 1] = '\r'
        then ending - 1
        else ending
      in
      process_line start stop line;
      if has_lf then lines (ending + 1) (line + 1)
      else { line; column = length - start + 1 }
  in
  try
    let final_position = lines 0 1 in
    let rec close_all () =
      match !levels with
      | _ :: (_ :: _ as rest) ->
          levels := rest;
          emit DEDENT final_position;
          close_all ()
      | _ -> ()
    in
    close_all ();
    emit EOF final_position;
    Ok (List.rev !tokens)
  with Lex_error error -> Error error
