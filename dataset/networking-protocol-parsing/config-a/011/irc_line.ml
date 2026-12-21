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

let parse input =
  let input_length = String.length input in
  let length =
    if input_length >= 2 && input.[input_length - 2] = '\r'
       && input.[input_length - 1] = '\n'
    then input_length - 2
    else input_length
  in
  let fail position description =
    raise (Parse_error { position; description })
  in
  let sub start stop = String.sub input start (stop - start) in
  let rec field_end i =
    if i = length || input.[i] = ' ' then i else field_end (i + 1)
  in
  let rec skip_spaces i =
    if i < length && input.[i] = ' ' then skip_spaces (i + 1) else i
  in
  let decode start stop =
    let buffer = Buffer.create (stop - start) in
    let rec loop i =
      if i < stop then
        if input.[i] <> '\\' then begin
          Buffer.add_char buffer input.[i];
          loop (i + 1)
        end else if i + 1 < stop then begin
          let c =
            match input.[i + 1] with
            | ':' -> ';'
            | 's' -> ' '
            | '\\' -> '\\'
            | 'r' -> '\r'
            | 'n' -> '\n'
            | c -> c
          in
          Buffer.add_char buffer c;
          loop (i + 2)
        end
    in
    loop start;
    Buffer.contents buffer
  in
  let parse_tags start stop =
    let rec entries pos acc =
      if pos = stop then fail pos "Empty tag";
      let rec find_end i =
        if i = stop || input.[i] = ';' then i else find_end (i + 1)
      in
      let ending = find_end pos in
      let rec find_equals i =
        if i = ending || input.[i] = '=' then i else find_equals (i + 1)
      in
      let equals = find_equals pos in
      if equals = pos then fail pos "Empty tag name";
      let key = sub pos equals in
      let value =
        if equals = ending then None else Some (decode (equals + 1) ending)
      in
      let acc = (key, value) :: acc in
      if ending = stop then List.rev acc else entries (ending + 1) acc
    in
    entries start []
  in
  try
    for i = 0 to length - 1 do
      match input.[i] with
      | '\000' | '\r' | '\n' -> fail i "Unexpected control character"
      | _ -> ()
    done;
    let tags, pos =
      if length > 0 && input.[0] = '@' then
        let ending = field_end 0 in
        let tags = parse_tags 1 ending in
        if ending = length then fail ending "Missing command";
        (tags, skip_spaces ending)
      else ([], 0)
    in
    let prefix, pos =
      if pos < length && input.[pos] = ':' then
        let ending = field_end pos in
        if ending = pos + 1 then fail (pos + 1) "Empty prefix";
        if ending = length then fail ending "Missing command";
        (Some (sub (pos + 1) ending), skip_spaces ending)
      else (None, pos)
    in
    if pos = length then fail pos "Missing command";
    let ending = field_end pos in
    let is_letter c =
      (c >= 'A' && c <= 'Z') || (c >= 'a' && c <= 'z')
    in
    let is_digit c = c >= '0' && c <= '9' in
    let all predicate =
      let rec loop i = i = ending || (predicate input.[i] && loop (i + 1)) in
      loop pos
    in
    let command =
      if all is_letter then Named (sub pos ending)
      else if ending - pos = 3 && all is_digit then
        Numeric (int_of_string (sub pos ending))
      else fail pos "Invalid command"
    in
    let rec parameters pos acc =
      let pos = skip_spaces pos in
      if pos = length then List.rev acc
      else if input.[pos] = ':' then
        List.rev (sub (pos + 1) length :: acc)
      else
        let ending = field_end pos in
        parameters ending (sub pos ending :: acc)
    in
    Ok { tags; prefix; command; params = parameters ending [] }
  with Parse_error error -> Error error
