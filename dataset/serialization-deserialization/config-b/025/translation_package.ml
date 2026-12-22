module M = Map.Make (String)
module S = Set.Make (String)
module P = Set.Make (struct
  type t = string * string
  let compare = Stdlib.compare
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
  languages : string option M.t;
  catalogs : message M.t M.t;
}

type t = {
  mutable active : package option;
  mutable pending : package option;
}

exception Failure_detail of error

let fail ?language ?key phase message =
  raise (Failure_detail { phase; message; language; key })

let protect f =
  try Ok (f ()) with Failure_detail e -> Error e

let create () = { active = None; pending = None }

let parse ?language text =
  try Yojson.Basic.from_string text with
  | Yojson.Json_error message -> fail ?language Reading ("JSON non valido: " ^ message)

let object_fields ?language ?key = function
  | `Assoc fields ->
      let _ = List.fold_left (fun seen (name, _) ->
        if S.mem name seen then
          fail ?language ?key Reading ("Campo duplicato: " ^ name);
        S.add name seen) S.empty fields in
      fields
  | _ -> fail ?language ?key Reading "Atteso un oggetto JSON"

let field ?language ?key fields name =
  match List.assoc_opt name fields with
  | Some value -> value
  | None -> fail ?language ?key Reading ("Campo mancante: " ^ name)

let string ?language ?key = function
  | `String value -> value
  | _ -> fail ?language ?key Reading "Attesa una stringa JSON"

let exact_fields ?language ?key fields names =
  List.iter (fun (name, _) ->
    if not (List.mem name names) then
      fail ?language ?key Reading ("Campo non previsto: " ^ name)) fields

let read_manifest text =
  let fields = object_fields (parse text) in
  exact_fields fields ["version"; "languages"];
  (match field fields "version" with
   | `Int 1 -> ()
   | _ -> fail Reading "Versione del manifesto non supportata");
  let entries = match field fields "languages" with
    | `List entries -> entries
    | _ -> fail Reading "languages deve essere un array"
  in
  let languages = List.fold_left (fun languages entry ->
    let fields = object_fields entry in
    let code = string (field fields "code") in
    exact_fields ~language:code fields ["code"; "fallback"];
    if M.mem code languages then
      fail ~language:code Reading "Codice lingua duplicato";
    let fallback = match field ~language:code fields "fallback" with
      | `Null -> None
      | value -> Some (string ~language:code value)
    in
    M.add code fallback languages) M.empty entries in
  M.iter (fun language fallback ->
    match fallback with
    | Some target when not (M.mem target languages) ->
        fail ~language Reading ("Fallback non dichiarato: " ^ target)
    | _ -> ()) languages;
  { languages; catalogs = M.empty }

let read_message ~language ~key json =
  let fields = object_fields ~language ~key json in
  let get name = field ~language ~key fields name in
  let text name = string ~language ~key (get name) in
  match text "type" with
  | "text" ->
      exact_fields ~language ~key fields ["type"; "value"];
      Text (text "value")
  | "plural" ->
      exact_fields ~language ~key fields ["type"; "one"; "other"];
      Plural (text "one", text "other")
  | "ref" ->
      exact_fields ~language ~key fields ["type"; "key"];
      Ref (text "key")
  | kind -> fail ~language ~key Reading ("Tipo di messaggio sconosciuto: " ^ kind)

let read_catalog ~language text =
  let fields = object_fields ~language (parse ~language text) in
  List.fold_left (fun catalog (key, json) ->
    M.add key (read_message ~language ~key json) catalog) M.empty fields

let begin_import t text = protect (fun () ->
  let package = read_manifest text in
  t.pending <- Some package)

let load_catalog t ~language text = protect (fun () ->
  let package = match t.pending with
    | Some package -> package
    | None -> fail ~language Reading "Nessuna importazione in corso"
  in
  if not (M.mem language package.languages) then
    fail ~language Reading "Lingua non dichiarata";
  let catalog = read_catalog ~language text in
  t.pending <- Some { package with catalogs = M.add language catalog package.catalogs })

let check_fallbacks package =
  let finished = ref S.empty in
  let rec visit path language =
    if S.mem language path then
      fail ~language Finalization "Ciclo nella catena di fallback";
    if not (S.mem language !finished) then begin
      (match M.find language package.languages with
       | None -> ()
       | Some target -> visit (S.add language path) target);
      finished := S.add language !finished
    end
  in
  M.iter (fun language _ -> visit S.empty language) package.languages

(* A node denotes the catalog containing a message, not the language
   from which a fallback search originally started. *)
let locate package phase ~language ~key =
  let rec search seen current =
    if S.mem current seen then
      fail ~language:current ~key phase "Ciclo nella catena di fallback";
    if not (M.mem current package.languages) then
      fail ~language:current ~key phase "Lingua non dichiarata";
    let catalog = match M.find_opt current package.catalogs with
      | Some catalog -> catalog
      | None -> fail ~language:current ~key phase "Catalogo assente"
    in
    match M.find_opt key catalog with
    | Some message -> current, message
    | None ->
        match M.find current package.languages with
        | Some next -> search (S.add current seen) next
        | None -> fail ~language ~key phase "Chiave non trovata nella catena di fallback"
  in
  search S.empty language

let follow package phase ~language ~key =
  let rec loop visited language key =
    let owner, message = locate package phase ~language ~key in
    let node = owner, key in
    if P.mem node visited then
      fail ~language:owner ~key phase "Ciclo nei riferimenti";
    match message with
    | Ref target -> loop (P.add node visited) owner target
    | Text _ | Plural _ -> owner, key, message
  in
  loop P.empty language key

let finalize t = protect (fun () ->
  let package = match t.pending with
    | Some package -> package
    | None -> fail Finalization "Nessuna importazione in corso"
  in
  M.iter (fun language _ ->
    if not (M.mem language package.catalogs) then
      fail ~language Finalization "Catalogo dichiarato non caricato") package.languages;
  check_fallbacks package;
  M.iter (fun language catalog ->
    M.iter (fun key message ->
      match message with
      | Ref _ -> ignore (follow package Finalization ~language ~key)
      | Text _ | Plural _ -> ()) catalog) package.catalogs;
  t.active <- Some package;
  t.pending <- None)

let is_name_char = function
  | 'a' .. 'z' | 'A' .. 'Z' | '0' .. '9' | '_' -> true
  | _ -> false

let substitute ~language ~key ~params text =
  let length = String.length text in
  let output = Buffer.create length in
  let rec scan i =
    if i < length then begin
      if text.[i] = '{' then begin
        let j = ref (i + 1) in
        while !j < length && is_name_char text.[!j] do incr j done;
        if !j > i + 1 && !j < length && text.[!j] = '}' then begin
          let name = String.sub text (i + 1) (!j - i - 1) in
          let value = match List.assoc_opt name params with
            | Some value -> value
            | None -> fail ~language ~key Resolution ("Parametro mancante: " ^ name)
          in
          Buffer.add_string output value;
          scan (!j + 1)
        end else begin
          Buffer.add_char output text.[i];
          scan (i + 1)
        end
      end else begin
        Buffer.add_char output text.[i];
        scan (i + 1)
      end
    end
  in
  scan 0;
  Buffer.contents output

let resolve t ~language ~key ~count ~params = protect (fun () ->
  let package = match t.active with
    | Some package -> package
    | None -> fail ~language ~key Resolution "Nessun pacchetto attivo"
  in
  let owner, terminal_key, message = follow package Resolution ~language ~key in
  let text, params = match message with
    | Text text -> text, params
    | Plural (one, other) ->
        let count = match count with
          | Some count -> count
          | None -> fail ~language:owner ~key:terminal_key Resolution "Conteggio obbligatorio"
        in
        (if count = 1 then one else other), ("count", string_of_int count) :: params
    | Ref _ -> assert false
  in
  substitute ~language:owner ~key:terminal_key ~params text)

let message_json = function
  | Text value -> `Assoc ["type", `String "text"; "value", `String value]
  | Plural (one, other) ->
      `Assoc ["type", `String "plural"; "one", `String one; "other", `String other]
  | Ref key -> `Assoc ["type", `String "ref"; "key", `String key]

let export t = protect (fun () ->
  let package = match t.active with
    | Some package -> package
    | None -> fail Resolution "Nessun pacchetto attivo da esportare"
  in
  let languages = M.bindings package.languages in
  let manifest = `Assoc [
    "version", `Int 1;
    "languages", `List (List.map (fun (code, fallback) ->
      `Assoc ["code", `String code;
              "fallback", (match fallback with None -> `Null | Some code -> `String code)]) languages)
  ] in
  let catalogs = List.map (fun (language, _) ->
    let catalog = M.find language package.catalogs in
    let json = `Assoc (List.map (fun (key, message) -> key, message_json message)
      (M.bindings catalog)) in
    language, Yojson.Basic.to_string json) languages in
  Yojson.Basic.to_string manifest, catalogs)
