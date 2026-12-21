type payload = Text of string | Binary of string

type file = {
  target : string;
  payload : payload;
}

type plan = {
  directories : string list;
  files : file list;
}

exception Missing_variables of string list
module Names = Set.Make (String)

let name_character = function
  | 'a' .. 'z' | 'A' .. 'Z' | '0' .. '9' | '_' -> true
  | _ -> false

let substitute variables missing input =
  let length = String.length input in
  let output = Buffer.create length in
  let rec scan i =
    if i < length then begin
      if i + 1 < length && input.[i] = '{' && input.[i + 1] = '{' then begin
        let j = ref (i + 2) in
        while !j < length && name_character input.[!j] do incr j done;
        if !j > i + 2 && !j + 1 < length
           && input.[!j] = '}' && input.[!j + 1] = '}' then begin
          let name = String.sub input (i + 2) (!j - i - 2) in
          (match Hashtbl.find_opt variables name with
           | Some value -> Buffer.add_string output value
           | None -> missing := Names.add name !missing);
          scan (!j + 2)
        end else begin
          Buffer.add_char output input.[i];
          scan (i + 1)
        end
      end else begin
        Buffer.add_char output input.[i];
        scan (i + 1)
      end
    end
  in
  scan 0;
  Buffer.contents output

let expand bindings (template : Loader.template) =
  let variables = Hashtbl.create (List.length bindings) in
  List.iter (fun (key, value) -> Hashtbl.replace variables key value) bindings;
  let missing = ref Names.empty in
  let sub = substitute variables missing in
  let directories = List.map sub template.directories in
  let files = List.map (fun (file : Loader.file) ->
    let target = sub file.target in
    let payload = match file.payload with
      | Loader.Text content -> Text (sub content)
      | Loader.Binary path -> Binary path
    in
    { target; payload }) template.files
  in
  if not (Names.is_empty !missing) then
    raise (Missing_variables (Names.elements !missing));
  let normalize = Common.relative_path ~operation:"validate_destination" in
  let directories = List.map normalize directories in
  let files = List.map (fun file -> { file with target = normalize file.target }) files in
  { directories; files }
