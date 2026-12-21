type kind = Text of string | Binary

type file = {
  source : string;
  target : string;
  kind : kind;
}

type t = {
  directories : string list;
  files : file list;
}

let invalid message = Common.fail "parse_json" message

let object_fields = function
  | `Assoc fields -> fields
  | _ -> invalid "Atteso un oggetto JSON"

let field name fields =
  match List.assoc_opt name fields with
  | Some value -> value
  | None -> invalid ("Campo mancante: " ^ name)

let string = function
  | `String value -> value
  | _ -> invalid "Attesa una stringa JSON"

let array = function
  | `List values -> values
  | _ -> invalid "Atteso un array JSON"

let json path =
  let contents = Common.read_file path in
  try Yojson.Safe.from_string contents with
  | Yojson.Json_error message -> Common.fail ~path "parse_json" message

let load_variables path =
  let fields = object_fields (json path) in
  let seen = Hashtbl.create 16 in
  List.map (fun (key, value) ->
    if Hashtbl.mem seen key then invalid ("Variabile duplicata: " ^ key);
    Hashtbl.add seen key ();
    key, string value) fields

let load path =
  let fields = object_fields (json path) in
  let directories = List.map string (array (field "directories" fields)) in
  let base = Filename.dirname path in
  let files = List.map (fun entry ->
    let fields = object_fields entry in
    let source_name = string (field "source" fields) in
    if source_name = "" || not (Filename.is_relative source_name)
       || String.contains source_name '\000' then
      Common.fail ~path:source_name "validate_source" "source deve essere un percorso relativo";
    let source = Filename.concat base source_name in
    let target = string (field "target" fields) in
    let kind = match string (field "kind" fields) with
      | "text" -> Text (Common.read_file source)
      | "binary" -> Binary
      | other -> invalid ("kind non valido: " ^ other)
    in
    { source; target; kind }) (array (field "files" fields))
  in
  { directories; files }
