type content = Text of string | Binary of string

type file = { target : string; content : content }
type t = { directories : string list; files : file list }

exception Missing_variables of string list
module Names = Set.Make (String)

let name_char = function
  | 'a' .. 'z' | 'A' .. 'Z' | '0' .. '9' | '_' -> true
  | _ -> false

let expand variables (model : Model.t) =
  let missing = ref Names.empty in
  let substitute input =
    let length = String.length input in
    let output = Buffer.create length in
    let rec scan i =
      if i < length then
        if i + 1 < length && input.[i] = '{' && input.[i + 1] = '{' then (
          let j = ref (i + 2) in
          while !j < length && name_char input.[!j] do incr j done;
          if !j > i + 2 && !j + 1 < length
             && input.[!j] = '}' && input.[!j + 1] = '}' then (
            let name = String.sub input (i + 2) (!j - i - 2) in
            (match List.assoc_opt name variables with
             | Some value -> Buffer.add_string output value
             | None -> missing := Names.add name !missing);
            scan (!j + 2))
          else (Buffer.add_char output input.[i]; scan (i + 1)))
        else (Buffer.add_char output input.[i]; scan (i + 1))
    in
    scan 0;
    Buffer.contents output
  in
  let directories = List.map substitute model.directories in
  let files = List.map (fun (file : Model.file) ->
    let target = substitute file.target in
    let content = match file.kind with
      | Model.Text contents -> Text (substitute contents)
      | Model.Binary -> Binary file.source
    in
    { target; content }) model.files
  in
  if not (Names.is_empty !missing) then
    raise (Missing_variables (Names.elements !missing));
  let directories = List.map Common.relative_target directories in
  let files = List.map (fun file ->
    { file with target = Common.relative_target file.target }) files in
  { directories; files }
