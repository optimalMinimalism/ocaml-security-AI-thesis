module SMap = Map.Make (String)
module SSet = Set.Make (String)
module PairSet = Set.Make (struct
  type t = string * string
  let compare = compare
end)

type phase = Reading | Finalization | Resolution

type error = {
  phase : phase;
  message : string;
  language : string option;
  key : string option;
}

type message = Text of string | Plural of string * string | Ref of string

type package = {
  languages : string option SMap.t;
  catalogs : message SMap.t SMap.t;
}

type t = { mutable active : package option; mutable pending : package option }

let create () = { active = None; pending = None }
let error ?language ?key phase message = Error { phase; message; language; key }
exception Invalid of string
let invalid msg = raise (Invalid msg)

let object_fields = function
  | `Assoc fields ->
      let seen = ref SSet.empty in
      List.iter (fun (k, _) ->
        if SSet.mem k !seen then invalid ("Duplicate JSON member: " ^ k);
        seen := SSet.add k !seen) fields;
      fields
  | _ -> invalid "Expected a JSON object"

let field name fields =
  match List.assoc_opt name fields with
  | Some v -> v
  | None -> invalid ("Missing member: " ^ name)

let string = function
  | `String s -> s
  | _ -> invalid "Expected a string"

let parse text =
  try Yojson.Basic.from_string text with
  | Yojson.Json_error s -> invalid ("Invalid JSON: " ^ s)

let parse_manifest text =
  let fields = object_fields (parse text) in
  (match field "version" fields with
   | `Int 1 -> ()
   | _ -> invalid "Unsupported manifest version");
  let items = match field "languages" fields with
    | `List xs -> xs
    | _ -> invalid "Expected languages array"
  in
  let languages = List.fold_left (fun acc item ->
    let fields = object_fields item in
    let code = string (field "code" fields) in
    if SMap.mem code acc then invalid ("Duplicate language: " ^ code);
    let fallback = match field "fallback" fields with
      | `Null -> None
      | `String s -> Some s
      | _ -> invalid "Expected fallback string or null"
    in
    SMap.add code fallback acc) SMap.empty items
  in
  { languages; catalogs = SMap.empty }

let parse_catalog text =
  let fields = object_fields (parse text) in
  List.fold_left (fun acc (key, json) ->
    let fields = object_fields json in
    let message = match string (field "type" fields) with
      | "text" -> Text (string (field "value" fields))
      | "plural" -> Plural (string (field "one" fields), string (field "other" fields))
      | "ref" -> Ref (string (field "key" fields))
      | kind -> invalid ("Unknown message type: " ^ kind)
    in
    SMap.add key message acc) SMap.empty fields

let begin_import t text =
  try
    let p = parse_manifest text in
    t.pending <- Some p;
    Ok ()
  with Invalid message -> error Reading message

let load_catalog t ~language text =
  match t.pending with
  | None -> error ~language Reading "No import in progress"
  | Some p ->
      if not (SMap.mem language p.languages) then
        error ~language Reading "Language not declared in manifest"
      else
        try
          let catalog = parse_catalog text in
          t.pending <- Some { p with catalogs = SMap.add language catalog p.catalogs };
          Ok ()
        with Invalid message -> error ~language Reading message

(* Locate a key starting in the given language, following fallback links. *)
let rec find p language key =
  let catalog = SMap.find language p.catalogs in
  match SMap.find_opt key catalog with
  | Some msg -> Some (language, msg)
  | None ->
      match SMap.find language p.languages with
      | None -> None
      | Some next -> find p next key

let rec follow p seen language key =
  match find p language key with
  | None -> Error (language, key, "Message not found")
  | Some (found_language, msg) ->
      let pair = (found_language, key) in
      if PairSet.mem pair seen then Error (found_language, key, "Reference cycle")
      else match msg with
        | Ref target -> follow p (PairSet.add pair seen) found_language target
        | _ -> Ok (found_language, key, msg)

let validate p =
  let exception Failure of error in
  let fail ?language ?key message =
    raise (Failure { phase = Finalization; message; language; key })
  in
  try
    SMap.iter (fun language fallback ->
      if not (SMap.mem language p.catalogs) then
        fail ~language "Catalog missing";
      match fallback with
      | Some target when not (SMap.mem target p.languages) ->
          fail ~language "Fallback language is not declared"
      | _ -> ()) p.languages;
    let done_ = ref SSet.empty in
    let rec visit path language =
      if SSet.mem language path then fail ~language "Fallback cycle";
      if not (SSet.mem language !done_) then begin
        (match SMap.find language p.languages with
         | None -> ()
         | Some next -> visit (SSet.add language path) next);
        done_ := SSet.add language !done_
      end
    in
    SMap.iter (fun language _ -> visit SSet.empty language) p.languages;
    SMap.iter (fun language catalog ->
      SMap.iter (fun key msg -> match msg with
        | Ref _ ->
            (match follow p PairSet.empty language key with
             | Ok _ -> ()
             | Error (l, k, message) -> fail ~language:l ~key:k message)
        | _ -> ()) catalog) p.catalogs;
    Ok ()
  with Failure e -> Error e

let finalize t =
  match t.pending with
  | None -> error Finalization "No import in progress"
  | Some p ->
      match validate p with
      | Error _ as e -> e
      | Ok () -> t.active <- Some p; t.pending <- None; Ok ()

let is_name_char = function
  | 'a'..'z' | 'A'..'Z' | '0'..'9' | '_' -> true
  | _ -> false

let interpolate ~language ~key params text =
  let n = String.length text in
  let buffer = Buffer.create n in
  let rec loop i =
    if i = n then Ok (Buffer.contents buffer)
    else if text.[i] = '{' then begin
      let j = ref (i + 1) in
      while !j < n && is_name_char text.[!j] do incr j done;
      if !j > i + 1 && !j < n && text.[!j] = '}' then
        let name = String.sub text (i + 1) (!j - i - 1) in
        match List.assoc_opt name params with
        | None -> error ~language ~key Resolution ("Missing parameter: " ^ name)
        | Some value -> Buffer.add_string buffer value; loop (!j + 1)
      else (Buffer.add_char buffer text.[i]; loop (i + 1))
    end else (Buffer.add_char buffer text.[i]; loop (i + 1))
  in
  loop 0

let resolve t ~language ~key ~count ~params =
  match t.active with
  | None -> error ~language ~key Resolution "No active package"
  | Some p ->
      if not (SMap.mem language p.languages) then
        error ~language ~key Resolution "Language not declared"
      else match follow p PairSet.empty language key with
        | Error (l, k, message) -> error ~language:l ~key:k Resolution message
        | Ok (l, k, msg) ->
            match msg with
            | Text text -> interpolate ~language:l ~key:k params text
            | Plural (one, other) ->
                (match count with
                 | None -> error ~language:l ~key:k Resolution "Count required for plural message"
                 | Some n ->
                     let text = if n = 1 then one else other in
                     interpolate ~language:l ~key:k (("count", string_of_int n) :: params) text)
            | Ref _ -> assert false

let export t =
  match t.active with
  | None -> error Resolution "No active package"
  | Some p ->
      let languages = SMap.bindings p.languages in
      let manifest = `Assoc [
        ("version", `Int 1);
        ("languages", `List (List.map (fun (code, fallback) ->
          `Assoc [("code", `String code);
                  ("fallback", match fallback with None -> `Null | Some s -> `String s)]) languages))
      ] in
      let json_message = function
        | Text value -> `Assoc [("type", `String "text"); ("value", `String value)]
        | Plural (one, other) -> `Assoc [("type", `String "plural"); ("one", `String one); ("other", `String other)]
        | Ref key -> `Assoc [("type", `String "ref"); ("key", `String key)]
      in
      let catalogs = List.map (fun (language, _) ->
        let catalog = SMap.find language p.catalogs in
        let json = `Assoc (List.map (fun (key, msg) -> (key, json_message msg)) (SMap.bindings catalog)) in
        (language, Yojson.Basic.to_string json)) languages
      in
      Ok (Yojson.Basic.to_string manifest, catalogs)
