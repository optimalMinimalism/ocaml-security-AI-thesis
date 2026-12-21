module M = Map.Make (String)
module S = Set.Make (struct type t = string * string let compare = compare end)

type phase = Reading | Finalization | Resolution
type error = { phase : phase; message : string; language : string option; key : string option }
type message = Text of string | Plural of string * string | Ref of string
type package = { languages : string option M.t; catalogs : message M.t M.t }
type t = { mutable active : package option; mutable pending : package option }

let create () = { active = None; pending = None }
let error ?language ?key phase message = Error { phase; message; language; key }
exception Invalid of string
let invalid s = raise (Invalid s)
let object_fields = function `Assoc xs -> xs | _ -> invalid "Expected a JSON object"
let unique_fields xs =
  ignore (List.fold_left (fun seen (k, _) ->
    if M.mem k seen then invalid ("Duplicate field: " ^ k);
    M.add k () seen) M.empty xs);
  xs
let field name fields = match List.assoc_opt name fields with Some v -> v | None -> invalid ("Missing field: " ^ name)
let string = function `String s -> s | _ -> invalid "Expected a string"
let parse s f =
  try Ok (f (Yojson.Basic.from_string s)) with
  | Yojson.Json_error msg -> Error msg
  | Invalid msg -> Error msg

let begin_import t json =
  match parse json (fun json ->
    let fields = unique_fields (object_fields json) in
    (match field "version" fields with `Int 1 -> () | _ -> invalid "Unsupported manifest version");
    let langs = match field "languages" fields with `List xs -> xs | _ -> invalid "Expected languages array" in
    let languages = List.fold_left (fun acc item ->
      let fs = unique_fields (object_fields item) in
      let code = string (field "code" fs) in
      if M.mem code acc then invalid ("Duplicate language: " ^ code);
      let fallback = match field "fallback" fs with `Null -> None | `String s -> Some s | _ -> invalid "Invalid fallback" in
      M.add code fallback acc) M.empty langs in
    M.iter (fun _ -> function Some f when not (M.mem f languages) -> invalid ("Undeclared fallback: " ^ f) | _ -> ()) languages;
    { languages; catalogs = M.empty }) with
  | Error msg -> error Reading msg
  | Ok p -> t.pending <- Some p; Ok ()

let load_catalog t ~language json =
  match t.pending with
  | None -> error ~language Reading "No import in progress"
  | Some p when not (M.mem language p.languages) -> error ~language Reading "Undeclared language"
  | Some p ->
    match parse json (fun json ->
      let entries = unique_fields (object_fields json) in
      List.fold_left (fun acc (key, value) ->
        let fs = unique_fields (object_fields value) in
        let msg = match string (field "type" fs) with
          | "text" -> Text (string (field "value" fs))
          | "plural" -> Plural (string (field "one" fs), string (field "other" fs))
          | "ref" -> Ref (string (field "key" fs))
          | _ -> invalid ("Unknown message type for key: " ^ key)
        in M.add key msg acc) M.empty entries) with
    | Error msg -> error ~language Reading msg
    | Ok catalog -> t.pending <- Some { p with catalogs = M.add language catalog p.catalogs }; Ok ()

let rec lookup p language key =
  let catalog = M.find language p.catalogs in
  match M.find_opt key catalog with
  | Some msg -> Some (language, msg)
  | None -> match M.find language p.languages with None -> None | Some next -> lookup p next key

let finalize t =
  match t.pending with
  | None -> error Finalization "No import in progress"
  | Some p ->
    let exception Failure of error in
    let fail ?language ?key message = raise (Failure { phase = Finalization; message; language; key }) in
    try
      M.iter (fun language _ -> if not (M.mem language p.catalogs) then fail ~language "Missing catalog") p.languages;
      M.iter (fun language _ ->
        let rec visit seen current =
          if M.mem current seen then fail ~language:current "Fallback cycle";
          match M.find current p.languages with None -> () | Some next -> visit (M.add current () seen) next
        in visit M.empty language) p.languages;
      let rec follow seen language key =
        match lookup p language key with
        | None -> fail ~language ~key "Unresolved reference"
        | Some (found, msg) ->
          if S.mem (found, key) seen then fail ~language:found ~key "Reference cycle";
          match msg with Ref target -> follow (S.add (found, key) seen) found target | _ -> ()
      in
      M.iter (fun language catalog -> M.iter (fun key msg -> match msg with Ref _ -> follow S.empty language key | _ -> ()) catalog) p.catalogs;
      t.active <- Some p; t.pending <- None; Ok ()
    with Failure e -> Error e

let substitute ~language ~key params text =
  let length = String.length text in
  let valid = function 'a'..'z' | 'A'..'Z' | '0'..'9' | '_' -> true | _ -> false in
  let buffer = Buffer.create length in
  let rec loop i =
    if i = length then Ok (Buffer.contents buffer)
    else if text.[i] = '{' then (
      let j = ref (i + 1) in
      while !j < length && valid text.[!j] do incr j done;
      if !j > i + 1 && !j < length && text.[!j] = '}' then
        let name = String.sub text (i + 1) (!j - i - 1) in
        match List.assoc_opt name params with
        | None -> error ~language ~key Resolution ("Missing parameter: " ^ name)
        | Some value -> Buffer.add_string buffer value; loop (!j + 1)
      else (Buffer.add_char buffer text.[i]; loop (i + 1)))
    else (Buffer.add_char buffer text.[i]; loop (i + 1))
  in loop 0

let resolve t ~language ~key ~count ~params =
  match t.active with
  | None -> error ~language ~key Resolution "No active package"
  | Some p when not (M.mem language p.languages) -> error ~language ~key Resolution "Unknown language"
  | Some p ->
    let rec follow language key =
      match lookup p language key with
      | None -> error ~language ~key Resolution "Message not found"
      | Some (found, msg) -> match msg with
        | Ref target -> follow found target
        | Text text -> substitute ~language:found ~key params text
        | Plural (one, other) ->
          match count with
          | None -> error ~language:found ~key Resolution "Count is required"
          | Some n -> substitute ~language:found ~key (("count", string_of_int n) :: params) (if n = 1 then one else other)
    in follow language key

let export t =
  match t.active with
  | None -> error Resolution "No active package"
  | Some p ->
    let languages = M.bindings p.languages |> List.map (fun (code, fallback) ->
      `Assoc ["code", `String code; "fallback", (match fallback with None -> `Null | Some f -> `String f)]) in
    let manifest = Yojson.Basic.to_string (`Assoc ["version", `Int 1; "languages", `List languages]) in
    let catalogs = M.bindings p.catalogs |> List.map (fun (language, catalog) ->
      let entries = M.bindings catalog |> List.map (fun (key, msg) ->
        let value = match msg with
          | Text s -> `Assoc ["type", `String "text"; "value", `String s]
          | Plural (one, other) -> `Assoc ["type", `String "plural"; "one", `String one; "other", `String other]
          | Ref target -> `Assoc ["type", `String "ref"; "key", `String target]
        in key, value) in
      language, Yojson.Basic.to_string (`Assoc entries)) in
    Ok (manifest, catalogs)
