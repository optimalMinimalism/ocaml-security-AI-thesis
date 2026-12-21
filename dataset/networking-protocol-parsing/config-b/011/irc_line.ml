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

let fail position description = raise (Parse_error { position; description })

let is_letter = function
  | 'A' .. 'Z' | 'a' .. 'z' -> true
  | _ -> false

let is_digit = function '0' .. '9' -> true | _ -> false

let decode_tag_value s start stop =
  let b = Buffer.create (stop - start) in
  let rec loop i =
    if i < stop then
      if s.[i] <> '\\' then (Buffer.add_char b s.[i]; loop (i + 1))
      else if i + 1 < stop then (
        let c = match s.[i + 1] with
          | ':' -> ';' | 's' -> ' ' | '\\' -> '\\'
          | 'r' -> '\r' | 'n' -> '\n' | c -> c
        in
        Buffer.add_char b c;
        loop (i + 2))
  in
  loop start;
  Buffer.contents b

let parse s =
  try
    let length = String.length s in
    let stop =
      if length >= 2 && s.[length - 2] = '\r' && s.[length - 1] = '\n'
      then length - 2 else length
    in
    for i = 0 to stop - 1 do
      match s.[i] with
      | '\r' | '\n' | '\000' -> fail i "Carattere non consentito nella riga"
      | _ -> ()
    done;
    let skip_spaces i =
      let j = ref i in
      while !j < stop && s.[!j] = ' ' do incr j done;
      !j
    in
    let field_end i =
      let j = ref i in
      while !j < stop && s.[!j] <> ' ' do incr j done;
      !j
    in
    if stop = 0 then fail 0 "Comando mancante";
    if s.[0] = ' ' then fail 0 "Spazio iniziale non consentito";
    let tags, after_tags =
      if s.[0] <> '@' then ([], 0)
      else
        let e = field_end 0 in
        if e = 1 then fail 1 "Lista di tag vuota";
        let rec collect start acc =
          if start = e then fail start "Tag vuoto";
          let ending = ref start in
          while !ending < e && s.[!ending] <> ';' do incr ending done;
          let equal = ref start in
          while !equal < !ending && s.[!equal] <> '=' do incr equal done;
          if !equal = start then fail start "Nome del tag vuoto";
          let key = String.sub s start (!equal - start) in
          let value =
            if !equal = !ending then None
            else Some (decode_tag_value s (!equal + 1) !ending)
          in
          let acc = (key, value) :: acc in
          if !ending = e then List.rev acc else collect (!ending + 1) acc
        in
        (collect 1 [], skip_spaces e)
    in
    let prefix, after_prefix =
      if after_tags < stop && s.[after_tags] = ':' then
        let e = field_end after_tags in
        if e = after_tags + 1 then fail (after_tags + 1) "Prefisso vuoto";
        (Some (String.sub s (after_tags + 1) (e - after_tags - 1)), skip_spaces e)
      else (None, after_tags)
    in
    if after_prefix >= stop then fail stop "Comando mancante";
    let command_end = field_end after_prefix in
    let command_length = command_end - after_prefix in
    let first = s.[after_prefix] in
    let command =
      if is_letter first then (
        for i = after_prefix + 1 to command_end - 1 do
          if not (is_letter s.[i]) then fail i "Carattere non valido nel comando testuale"
        done;
        Named (String.sub s after_prefix command_length))
      else if is_digit first then (
        for i = after_prefix to command_end - 1 do
          if not (is_digit s.[i]) then fail i "Carattere non valido nella risposta numerica";
          if i - after_prefix >= 3 then fail i "La risposta numerica deve avere tre cifre"
        done;
        if command_length <> 3 then fail command_end "La risposta numerica deve avere tre cifre";
        Numeric (int_of_string (String.sub s after_prefix command_length)))
      else fail after_prefix "Comando non valido"
    in
    let rec params i acc =
      let i = skip_spaces i in
      if i = stop then List.rev acc
      else if s.[i] = ':' then
        List.rev (String.sub s (i + 1) (stop - i - 1) :: acc)
      else
        let e = field_end i in
        params e (String.sub s i (e - i) :: acc)
    in
    Ok { tags; prefix; command; params = params command_end [] }
  with Parse_error e -> Error e
