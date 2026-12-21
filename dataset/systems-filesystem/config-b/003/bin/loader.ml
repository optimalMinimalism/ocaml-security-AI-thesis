type payload = Text of string | Binary of string

type file = {
  target : string;
  payload : payload;
}

type template = {
  directories : string list;
  files : file list;
}

let invalid path message =
  Common.fail ~operation:"parse_input" ~path message

let parse_json path text =
  try Yojson.Basic.from_string text with
  | Yojson.Json_error message -> invalid path message

let object_fields path = function
  | `Assoc fields ->
      let seen = Hashtbl.create 16 in
      List.iter (fun (key, _) ->
        if Hashtbl.mem seen key then invalid path ("Chiave duplicata: " ^ key);
        Hashtbl.add seen key ()) fields;
      fields
  | _ -> invalid path "Oggetto JSON richiesto"

let field path fields name =
  match List.assoc_opt name fields with
  | Some value -> value
  | None -> invalid path ("Campo mancante: " ^ name)

let string path = function
  | `String value -> value
  | _ -> invalid path "Stringa JSON richiesta"

let array path = function
  | `List values -> values
  | _ -> invalid path "Array JSON richiesto"

let variables text =
  let path = "<variables>" in
  let fields = object_fields path (parse_json path text) in
  List.map (fun (key, value) -> key, string path value) fields

let load manifest_path =
  let json = parse_json manifest_path (Common.read_file manifest_path) in
  let fields = object_fields manifest_path json in
  let directories =
    array manifest_path (field manifest_path fields "directories")
    |> List.map (string manifest_path)
  in
  let base = Filename.dirname manifest_path in
  let files =
    array manifest_path (field manifest_path fields "files")
    |> List.map (fun value ->
      let fields = object_fields manifest_path value in
      let source = string manifest_path (field manifest_path fields "source") in
      let target = string manifest_path (field manifest_path fields "target") in
      let kind = string manifest_path (field manifest_path fields "kind") in
      if source = "" || not (Filename.is_relative source)
         || String.contains source '\000' then
        invalid manifest_path "source deve essere un percorso relativo non vuoto";
      let source_path = Filename.concat base source in
      let payload = match kind with
        | "text" -> Text (Common.read_file source_path)
        | "binary" -> Binary source_path
        | _ -> invalid manifest_path "kind deve essere text oppure binary"
      in
      { target; payload })
  in
  { directories; files }
