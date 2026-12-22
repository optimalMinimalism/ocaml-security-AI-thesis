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
let is_vendor_char c = is_key_char c || c = '.'

let decode_value s first last =
  let buffer = Buffer.create (last - first) in
  let rec loop i =
    if i < last then
      if s.[i] <> '\\' then (
        Buffer.add_char buffer s.[i];
        loop (i + 1)
      ) else if i + 1 < last then (
        let c =
          match s.[i + 1] with
          | ':' -> ';'
          | 's' -> ' '
          | '\\' -> '\\'
          | 'r' -> '\r'
          | 'n' -> '\n'
          | c -> c
        in
        Buffer.add_char buffer c;
        loop (i + 2)
      )
  in
  loop first;
  Buffer.contents buffer

let validate_key s first last =
  let start =
    if first < last && s.[first] = '+' then first + 1 else first
  in
  if start = last then fail start "Nome del tag mancante";
  let slash = ref None in
  for i = start to last - 1 do
    if s.[i] = '/' then
      match !slash with
      | None -> slash := Some i
      | Some _ -> fail i "Separatore vendor duplicato nel tag"
  done;
  let key_start =
    match !slash with
    | None -> start
    | Some p ->
        if p = start then fail p "Vendor del tag vuoto";
        for i = start to p - 1 do
          if not (is_vendor_char s.[i]) then
            fail i "Carattere non valido nel vendor del tag"
        done;
        p + 1
  in
  if key_start = last then fail key_start "Nome del tag mancante";
  for i = key_start to last - 1 do
    if not (is_key_char s.[i]) then
      fail i "Carattere non valido nel nome del tag"
  done

let parse_tags s first last =
  let rec loop start acc =
    let stop = ref start in
    while !stop < last && s.[!stop] <> ';' do
      incr stop
    done;
    if start = !stop then fail start "Tag vuoto";
    let equal = ref start in
    while !equal < !stop && s.[!equal] <> '=' do
      incr equal
    done;
    validate_key s start !equal;
    let key = String.sub s start (!equal - start) in
    let value =
      if !equal = !stop then None
      else Some (decode_value s (!equal + 1) !stop)
    in
    let acc = (key, value) :: acc in
    if !stop = last then List.rev acc
    else loop (!stop + 1) acc
  in
  loop first []

let parse s =
  try
    let length = String.length s in
    let limit =
      if length >= 2 && s.[length - 2] = '\r' && s.[length - 1] = '\n'
      then length - 2
      else length
    in
    for i = 0 to limit - 1 do
      match s.[i] with
      | '\000' -> fail i "NUL non ammesso nella riga IRC"
      | '\r' | '\n' -> fail i "CR o LF interno o terminatore incompleto"
      | _ -> ()
    done;
    let token_end start =
      let i = ref start in
      while !i < limit && s.[!i] <> ' ' do
        incr i
      done;
      !i
    in
    let skip_spaces start =
      let i = ref start in
      while !i < limit && s.[!i] = ' ' do
        incr i
      done;
      !i
    in
    if limit = 0 then fail 0 "Comando mancante";
    if s.[0] = ' ' then fail 0 "Spazio iniziale non ammesso";
    let tags, after_tags =
      if s.[0] = '@' then (
        let stop = token_end 1 in
        let tags = parse_tags s 1 stop in
        (tags, skip_spaces stop)
      ) else ([], 0)
    in
    let prefix, command_start =
      if after_tags < limit && s.[after_tags] = ':' then (
        let start = after_tags + 1 in
        let stop = token_end start in
        if start = stop then fail start "Prefisso vuoto";
        (Some (String.sub s start (stop - start)), skip_spaces stop)
      ) else (None, after_tags)
    in
    if command_start = limit then fail limit "Comando mancante";
    let command_end = token_end command_start in
    let command_length = command_end - command_start in
    let command =
      if is_digit s.[command_start] then (
        for i = command_start to command_end - 1 do
          if not (is_digit s.[i]) then
            fail i "Carattere non numerico nella risposta numerica"
        done;
        if command_length <> 3 then
          fail
            (if command_length > 3 then command_start + 3 else command_end)
            "La risposta numerica deve contenere tre cifre";
        Numeric (int_of_string (String.sub s command_start command_length))
      ) else (
        for i = command_start to command_end - 1 do
          if not (is_letter s.[i]) then
            fail i "Il comando testuale deve contenere solo lettere ASCII"
        done;
        Named (String.sub s command_start command_length)
      )
    in
    let rec read_params start acc =
      let start = skip_spaces start in
      if start = limit then List.rev acc
      else if s.[start] = ':' then
        List.rev (String.sub s (start + 1) (limit - start - 1) :: acc)
      else
        let stop = token_end start in
        read_params stop (String.sub s start (stop - start) :: acc)
    in
    let params = read_params command_end [] in
    Ok { tags; prefix; command; params }
  with Parse_error error -> Error error
