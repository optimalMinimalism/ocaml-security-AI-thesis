type command = Named of string | Numeric of int

type tag = string * string option

type message = {
  tags : tag list;
  prefix : string option;
  command : command;
  params : string list;
}

type error = {
  position : int;
  description : string;
}

exception Parse_error of error

let fail position description =
  raise (Parse_error { position; description })

let is_letter = function
  | 'A' .. 'Z' | 'a' .. 'z' -> true
  | _ -> false

let is_digit = function
  | '0' .. '9' -> true
  | _ -> false

let is_key_char c = is_letter c || is_digit c || c = '-'

let decode_value s first last =
  let buffer = Buffer.create (last - first) in
  let i = ref first in
  while !i < last do
    if s.[!i] = '\\' then begin
      incr i;
      if !i < last then begin
        let c =
          match s.[!i] with
          | ':' -> ';'
          | 's' -> ' '
          | '\\' -> '\\'
          | 'r' -> '\r'
          | 'n' -> '\n'
          | c -> c
        in
        Buffer.add_char buffer c;
        incr i
      end
    end else begin
      Buffer.add_char buffer s.[!i];
      incr i
    end
  done;
  Buffer.contents buffer

let validate_key s first last =
  let start = if first < last && s.[first] = '+' then first + 1 else first in
  if start = last then fail start "Nome del tag mancante";
  let slash = ref None in
  for i = start to last - 1 do
    if s.[i] = '/' then
      match !slash with
      | None -> slash := Some i
      | Some _ -> fail i "Separatore '/' ripetuto nella chiave del tag"
  done;
  let name_start =
    match !slash with
    | None -> start
    | Some separator ->
        if separator = start then fail separator "Vendor del tag vuoto";
        for i = start to separator - 1 do
          if not (is_key_char s.[i] || s.[i] = '.') then
            fail i "Carattere non valido nel vendor del tag"
        done;
        separator + 1
  in
  if name_start = last then fail last "Nome del tag mancante";
  for i = name_start to last - 1 do
    if not (is_key_char s.[i]) then
      fail i "Carattere non valido nel nome del tag"
  done

let parse_tags s first last =
  let rec loop start acc =
    let stop = ref start in
    while !stop < last && s.[!stop] <> ';' do incr stop done;
    if start = !stop then fail start "Tag vuoto";
    let equals = ref start in
    while !equals < !stop && s.[!equals] <> '=' do incr equals done;
    validate_key s start !equals;
    let key = String.sub s start (!equals - start) in
    let value =
      if !equals = !stop then None
      else Some (decode_value s (!equals + 1) !stop)
    in
    let acc = (key, value) :: acc in
    if !stop = last then List.rev acc
    else loop (!stop + 1) acc
  in
  loop first []

let parse input =
  try
    let length = String.length input in
    let limit =
      if length >= 2 && input.[length - 2] = '\r'
         && input.[length - 1] = '\n'
      then length - 2
      else length
    in
    for i = 0 to limit - 1 do
      match input.[i] with
      | '\000' -> fail i "NUL non ammesso nella riga IRC"
      | '\r' | '\n' -> fail i "CR o LF ammesso solo come terminatore CRLF finale"
      | _ -> ()
    done;
    let skip_spaces start =
      let i = ref start in
      while !i < limit && input.[!i] = ' ' do incr i done;
      !i
    in
    let token_end start =
      let i = ref start in
      while !i < limit && input.[!i] <> ' ' do incr i done;
      !i
    in
    let start = skip_spaces 0 in
    let tags, after_tags =
      if start < limit && input.[start] = '@' then begin
        let stop = token_end (start + 1) in
        let tags = parse_tags input (start + 1) stop in
        (tags, skip_spaces stop)
      end else ([], start)
    in
    let prefix, command_start =
      if after_tags < limit && input.[after_tags] = ':' then begin
        let first = after_tags + 1 in
        let stop = token_end first in
        if first = stop then fail first "Prefisso vuoto";
        (Some (String.sub input first (stop - first)), skip_spaces stop)
      end else (None, after_tags)
    in
    if command_start = limit then fail limit "Comando mancante";
    let command_stop = token_end command_start in
    let command_length = command_stop - command_start in
    let command_text = String.sub input command_start command_length in
    let command =
      if is_digit input.[command_start] then begin
        for i = command_start to command_stop - 1 do
          if not (is_digit input.[i]) then
            fail i "La risposta numerica deve contenere solo cifre ASCII"
        done;
        if command_length <> 3 then
          fail (if command_length > 3 then command_start + 3 else command_stop)
            "La risposta numerica deve avere esattamente tre cifre";
        Numeric (int_of_string command_text)
      end else begin
        for i = command_start to command_stop - 1 do
          if not (is_letter input.[i]) then
            fail i "Il comando testuale deve contenere solo lettere ASCII"
        done;
        Named command_text
      end
    in
    let rec parameters position acc =
      let first = skip_spaces position in
      if first = limit then List.rev acc
      else if input.[first] = ':' then
        List.rev (String.sub input (first + 1) (limit - first - 1) :: acc)
      else
        let stop = token_end first in
        parameters stop (String.sub input first (stop - first) :: acc)
    in
    let params = parameters command_stop [] in
    Ok { tags; prefix; command; params }
  with Parse_error error -> Error error
