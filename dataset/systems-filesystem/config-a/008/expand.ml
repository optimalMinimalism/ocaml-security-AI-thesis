type prepared_file = { target : string; contents : string }
type prepared = { directories : string list; files : prepared_file list }
module Names = Set.Make(String)
let valid c = (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || (c >= '0' && c <= '9') || c = '_'
let prepare ~manifest_path model variables =
  let missing = ref Names.empty in
  let expand s =
    let b = Buffer.create (String.length s) in
    let len = String.length s in
    let rec loop i =
      if i < len then
        if i + 1 < len && s.[i] = '{' && s.[i+1] = '{' then (
          let j = ref (i+2) in
          while !j < len && valid s.[!j] do incr j done;
          if !j > i+2 && !j+1 < len && s.[!j] = '}' && s.[!j+1] = '}' then (
            let name = String.sub s (i+2) (!j-i-2) in
            (match List.assoc_opt name variables with
             | Some value -> Buffer.add_string b value
             | None -> missing := Names.add name !missing);
            loop (!j+2)
          ) else (Buffer.add_char b s.[i]; loop (i+1))
        ) else (Buffer.add_char b s.[i]; loop (i+1))
    in loop 0; Buffer.contents b
  in
  let directories = List.map expand model.Model.directories in
  let base = Filename.dirname manifest_path in
  let files = List.map (fun (f : Model.file) ->
    let target = expand f.target in
    let contents = Model.read_file (Filename.concat base f.source) in
    let contents = match f.kind with Model.Text -> expand contents | Model.Binary -> contents in
    { target; contents }) model.files in
  if Names.is_empty !missing then Ok { directories; files }
  else Error (Names.elements !missing)
