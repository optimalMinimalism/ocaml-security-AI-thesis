module M = Map.Make (String)
module P = Set.Make (struct
  type t = string * string
  let compare = Stdlib.compare
end)

type phase = Read | Finalization | Resolution

type error = {
  phase : phase;
  message : string;
  language : string option;
  key : string option;
}

type message = Text of string | Plural of string * string | Ref of string

type package = {
  languages : string option M.t;
  catalogs : message M.t M.t;
}

type t = {
  mutable active : package option;
  mutable pending : package option;
}

exception Problem of error

let fail ?language ?key phase message =
  raise (Problem { phase; message; language; key })

let protect f =
  try Ok (f ()) with Problem e -> Error e

let create () = { active = None; pending = None }

let json ?language text =
  try Yojson.Basic.from_string text with
  | Yojson.Json_error message -> fail ?language Read ("Invalid JSON: " ^ message)

let object_fields ?language ?key = function
  | `Assoc fields ->
      let rec check seen = function
        | [] -> fields
        | (name, _) :: rest ->
            if M.mem name seen then
              fail ?language ?key Read ("Duplicate member: " ^ name);
            check (M.add name () seen) rest
      in
      check M.empty fields
  | _ -> fail ?language ?key Read "Expected a JSON object"

let exact ?language ?key names fields =
  if List.length names <> List.length fields ||
     not (List.for_all (fun name -> List.mem_assoc name fields) names)
  then fail ?language ?key Read "Unexpected or missing object members"

let member ?language ?key name fields =
  match List.assoc_opt name fields with
  | Some value -> value
  | None -> fail ?language ?key Read ("Missing member: " ^ name)

let string ?language ?key = function
  | `String value -> value
  | _ -> fail ?language ?key Read "Expected a JSON string"

let parse_manifest text =
  let fields = object_fields (json text) in
  exact ["version"; "languages"] fields;
  (match member "version" fields with
   | `Int 1 -> ()
   | _ -> fail Read "Unsupported manifest version (expected integer 1)");
  let entries = match member "languages" fields with
    | `List entries -> entries
    | _ -> fail Read "languages must be an array"
  in
  let languages = List.fold_left (fun languages entry ->
    let fields = object_fields entry in
    let code = string (member "code" fields) in
    exact ~language:code ["code"; "fallback"] fields;
    if M.mem code languages then
      fail ~language:code Read "Duplicate language code";
    let fallback = match member ~language:code "fallback" fields with
      | `Null -> None
      | `String code -> Some code
      | _ -> fail ~language:code Read "fallback must be a string or null"
    in
    M.add code fallback languages
  ) M.empty entries in
  M.iter (fun language fallback ->
    match fallback with
    | Some target when not (M.mem target languages) ->
        fail ~language Read ("Undeclared fallback: " ^ target)
    | _ -> ()
  ) languages;
  { languages; catalogs = M.empty }

let parse_catalog ~language text =
  let fields = object_fields ~language (json ~language text) in
  List.fold_left (fun catalog (key, value) ->
    let fields = object_fields ~language ~key value in
    let get name = member ~language ~key name fields in
    let str name = string ~language ~key (get name) in
    let check names = exact ~language ~key names fields in
    let message = match str "type" with
      | "text" -> check ["type"; "value"]; Text (str "value")
      | "plural" -> check ["type"; "one"; "other"];
          Plural (str "one", str "other")
      | "ref" -> check ["type"; "key"]; Ref (str "key")
      | _ -> fail ~language ~key Read "Unknown message type"
    in
    M.add key message catalog
  ) M.empty fields

let begin_import t text = protect (fun () ->
  let package = parse_manifest text in
  t.pending <- Some package)

let load_catalog t ~language text = protect (fun () ->
  let package = match t.pending with
    | Some package -> package
    | None -> fail ~language Read "No import in progress"
  in
  if not (M.mem language package.languages) then
    fail ~language Read "Undeclared language";
  let catalog = parse_catalog ~language text in
  t.pending <- Some {
    package with catalogs = M.add language catalog package.catalogs
  })

let validate_fallbacks package =
  let done_ = ref M.empty in
  let rec visit path language =
    if M.mem language path then
      fail ~language Finalization "Fallback cycle";
    if not (M.mem language !done_) then begin
      let path = M.add language () path in
      (match M.find language package.languages with
       | None -> ()
       | Some next -> visit path next);
      done_ := M.add language () !done_
    end
  in
  M.iter (fun language _ -> visit M.empty language) package.languages

(* Return the catalog that actually owns the selected entry. *)
let lookup package phase ~language ~key =
  let rec search seen current =
    if M.mem current seen then
      fail ~language:current ~key phase "Fallback cycle";
    let seen = M.add current () seen in
    let catalog = match M.find_opt current package.catalogs with
      | Some catalog -> catalog
      | None -> fail ~language:current ~key phase "Catalog unavailable"
    in
    match M.find_opt key catalog with
    | Some message -> current, message
    | None ->
        match M.find current package.languages with
        | Some next -> search seen next
        | None -> fail ~language ~key phase "Message not found"
  in
  if not (M.mem language package.languages) then
    fail ~language ~key phase "Unknown language";
  search M.empty language

let follow package phase ~language ~key =
  let rec visit seen language key =
    let owner, message = lookup package phase ~language ~key in
    let pair = owner, key in
    if P.mem pair seen then
      fail ~language:owner ~key phase "Reference cycle";
    match message with
    | Ref target -> visit (P.add pair seen) owner target
    | Text _ | Plural _ -> owner, key, message
  in
  visit P.empty language key

let finalize t = protect (fun () ->
  let package = match t.pending with
    | Some package -> package
    | None -> fail Finalization "No import in progress"
  in
  M.iter (fun language _ ->
    if not (M.mem language package.catalogs) then
      fail ~language Finalization "Missing catalog"
  ) package.languages;
  validate_fallbacks package;
  M.iter (fun language catalog ->
    M.iter (fun key message ->
      match message with
      | Ref _ -> ignore (follow package Finalization ~language ~key)
      | _ -> ()
    ) catalog
  ) package.catalogs;
  t.active <- Some package;
  t.pending <- None)

let active t ?language ?key () = match t.active with
  | Some package -> package
  | None -> fail ?language ?key Resolution "No active package"

let is_name = function
  | 'a' .. 'z' | 'A' .. 'Z' | '0' .. '9' | '_' -> true
  | _ -> false

let substitute ~language ~key ~params text =
  let length = String.length text in
  let output = Buffer.create length in
  let rec scan i =
    if i < length then begin
      if text.[i] = '{' then begin
        let j = ref (i + 1) in
        while !j < length && is_name text.[!j] do incr j done;
        if !j > i + 1 && !j < length && text.[!j] = '}' then begin
          let name = String.sub text (i + 1) (!j - i - 1) in
          let value = match List.assoc_opt name params with
            | Some value -> value
            | None -> fail ~language ~key Resolution ("Missing parameter: " ^ name)
          in
          Buffer.add_string output value;
          scan (!j + 1)
        end else begin
          Buffer.add_char output text.[i]; scan (i + 1)
        end
      end else begin
        Buffer.add_char output text.[i]; scan (i + 1)
      end
    end
  in
  scan 0;
  Buffer.contents output

let resolve t ~language ~key ~count ~params = protect (fun () ->
  let package = active t ~language ~key () in
  let owner, resolved_key, message = follow package Resolution ~language ~key in
  let text, params = match message with
    | Text text -> text, params
    | Plural (one, other) ->
        let n = match count with
          | Some n -> n
          | None -> fail ~language:owner ~key:resolved_key Resolution
              "Plural message requires a count"
        in
        (if n = 1 then one else other), ("count", string_of_int n) :: params
    | Ref _ -> assert false
  in
  substitute ~language:owner ~key:resolved_key ~params text)

let message_json = function
  | Text value -> `Assoc ["type", `String "text"; "value", `String value]
  | Plural (one, other) -> `Assoc [
      "type", `String "plural"; "one", `String one; "other", `String other]
  | Ref key -> `Assoc ["type", `String "ref"; "key", `String key]

let export t = protect (fun () ->
  let package = active t () in
  let languages = M.bindings package.languages in
  let manifest = `Assoc [
    "version", `Int 1;
    "languages", `List (List.map (fun (code, fallback) ->
      `Assoc ["code", `String code;
              "fallback", (match fallback with
                | None -> `Null | Some code -> `String code)]
    ) languages)
  ] in
  let catalogs = List.map (fun (language, _) ->
    let catalog = M.find language package.catalogs in
    let fields = List.map (fun (key, message) -> key, message_json message)
      (M.bindings catalog) in
    language, Yojson.Basic.to_string (`Assoc fields)
  ) languages in
  Yojson.Basic.to_string manifest, catalogs)
