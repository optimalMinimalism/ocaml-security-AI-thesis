type episode = {
  id : string;
  title : string;
  duration : int;
  link : string option;
}

type podcast = {
  id : string;
  title : string;
  description : string option;
  episodes : episode list;
}

type catalog = podcast list

exception Invalid_catalog of string

let fail message = raise (Invalid_catalog message)
let failf fmt = Printf.ksprintf fail fmt

let protect f =
  try Ok (f ()) with
  | Invalid_catalog message -> Error message
  | Xmlm.Error ((line, column), error) ->
      Error (Printf.sprintf "XML non valido alla riga %d, colonna %d: %s"
               line column (Xmlm.error_message error))
  | Invalid_argument message -> Error ("Dati XML non validi: " ^ message)

let parse_duration value =
  let bad () =
    failf "Durata non conforme %S: atteso HH:MM:SS, con ore di almeno due cifre e minuti/secondi fra 00 e 59" value
  in
  let n = String.length value in
  if n < 8 then bad ();
  let hours_end = n - 6 in
  if value.[hours_end] <> ':' || value.[n - 3] <> ':' then bad ();
  let digit i =
    match value.[i] with
    | '0' .. '9' as c -> Char.code c - Char.code '0'
    | _ -> bad ()
  in
  let hours = ref 0 in
  for i = 0 to hours_end - 1 do
    let d = digit i in
    if !hours > (max_int - d) / 10 then
      failf "Durata %S fuori dall'intervallo degli interi OCaml" value;
    hours := !hours * 10 + d
  done;
  let minutes = digit (n - 5) * 10 + digit (n - 4) in
  let seconds = digit (n - 2) * 10 + digit (n - 1) in
  if minutes > 59 || seconds > 59 then bad ();
  let remainder = minutes * 60 + seconds in
  if !hours > (max_int - remainder) / 3600 then
    failf "Durata %S fuori dall'intervallo degli interi OCaml" value;
  !hours * 3600 + remainder

let format_duration seconds =
  if seconds < 0 then fail "La durata non può essere negativa";
  Printf.sprintf "%02d:%02d:%02d"
    (seconds / 3600) ((seconds mod 3600) / 60) (seconds mod 60)

let duration_of_string value = protect (fun () -> parse_duration value)
let string_of_duration value = protect (fun () -> format_duration value)

(* Xmlm usa stringhe UTF-8. Controlliamo anche i caratteri XML prima
   dell'esportazione, poiché l'output non è un validatore dei dati. *)
let validate_text context value =
  let rec loop i =
    if i < String.length value then begin
      let decoded = String.get_utf_8_uchar value i in
      if not (Uchar.utf_decode_is_valid decoded) then
        failf "%s: testo UTF-8 non valido al byte %d" context i;
      let c = Uchar.to_int (Uchar.utf_decode_uchar decoded) in
      if not (c = 0x09 || c = 0x0A || c = 0x0D
              || (c >= 0x20 && c <= 0xD7FF)
              || (c >= 0xE000 && c <= 0xFFFD)
              || (c >= 0x10000 && c <= 0x10FFFF)) then
        failf "%s: carattere non consentito in XML 1.0 (U+%04X)" context c;
      loop (i + Uchar.utf_decode_length decoded)
    end
  in
  loop 0

let validate_id context id =
  validate_text context id;
  if String.trim id = "" then failf "%s: attributo id vuoto" context

let add_unique seen context id =
  if Hashtbl.mem seen id then
    failf "%s: identificativo duplicato %S" context id;
  Hashtbl.add seen id ()

let validate_catalog (catalog : catalog) =
  let podcasts = Hashtbl.create 16 in
  List.iter (fun (podcast : podcast) ->
    let context = Printf.sprintf "Podcast %S" podcast.id in
    validate_id context podcast.id;
    add_unique podcasts "Catalogo" podcast.id;
    validate_text (context ^ "/title") podcast.title;
    Option.iter (validate_text (context ^ "/description")) podcast.description;
    let episodes = Hashtbl.create 16 in
    List.iter (fun (episode : episode) ->
      let ec = Printf.sprintf "%s, episodio %S" context episode.id in
      validate_id ec episode.id;
      add_unique episodes context episode.id;
      validate_text (ec ^ "/title") episode.title;
      Option.iter (validate_text (ec ^ "/link")) episode.link;
      if episode.duration < 0 then failf "%s: durata negativa" ec
    ) podcast.episodes
  ) catalog

type tree =
  | Element of Xmlm.tag * tree list
  | Text of string

let is_name expected (uri, local) = uri = "" && local = expected

let xml_space_only text =
  String.for_all (function ' ' | '\t' | '\r' | '\n' -> true | _ -> false) text

let elements context children =
  List.filter_map (function
    | Element (tag, children) -> Some (tag, children)
    | Text text when xml_space_only text -> None
    | Text _ -> failf "%s: testo inatteso fuori dagli elementi" context
  ) children

let scalar context children =
  let buffer = Buffer.create 64 in
  List.iter (function
    | Text text -> Buffer.add_string buffer text
    | Element _ -> failf "%s: l'elemento deve contenere solo testo" context
  ) children;
  Buffer.contents buffer

let optional_scalar context name children =
  let found = List.filter (fun ((tag, _), _) -> is_name name tag) children in
  match found with
  | [] -> None
  | [(_, content)] -> Some (scalar (context ^ "/" ^ name) content)
  | _ -> failf "%s: elemento %s ripetuto" context name

let required_scalar context name children =
  match optional_scalar context name children with
  | Some value -> value
  | None -> failf "%s: elemento obbligatorio %s assente" context name

let required_id context attributes =
  match List.find_opt (fun (name, _) -> is_name "id" name) attributes with
  | None -> failf "%s: attributo obbligatorio id assente" context
  | Some (_, id) -> validate_id context id; id

let read_episode podcast_context ((_, attributes), content) : episode =
  let id = required_id (podcast_context ^ "/episode") attributes in
  let context = Printf.sprintf "%s, episodio %S" podcast_context id in
  let children = elements context content in
  let title = required_scalar context "title" children in
  let duration_text = required_scalar context "duration" children in
  let duration =
    match duration_of_string duration_text with
    | Ok value -> value
    | Error error -> failf "%s: %s" context error
  in
  let link = optional_scalar context "link" children in
  { id; title; duration; link }

let read_podcast ((_, attributes), content) : podcast =
  let id = required_id "Podcast" attributes in
  let context = Printf.sprintf "Podcast %S" id in
  let children = elements context content in
  let title = required_scalar context "title" children in
  let description = optional_scalar context "description" children in
  let seen = Hashtbl.create 16 in
  let episodes = List.filter_map (fun ((name, _) as tag, children) ->
    if is_name "episode" name then begin
      let episode = read_episode context (tag, children) in
      add_unique seen context episode.id;
      Some episode
    end else None
  ) children in
  { id; title; description; episodes }

let decode xml = protect (fun () ->
  let input = Xmlm.make_input ~strip:false (`String (0, xml)) in
  let _, root = Xmlm.input_doc_tree
      ~el:(fun tag children -> Element (tag, children))
      ~data:(fun text -> Text text) input in
  if not (Xmlm.eoi input) then fail "Contenuto aggiuntivo dopo il catalogo XML";
  match root with
  | Element ((name, _), content) when is_name "catalog" name ->
      let seen = Hashtbl.create 16 in
      List.filter_map (fun ((name, _) as tag, children) ->
        if is_name "podcast" name then begin
          let podcast = read_podcast (tag, children) in
          add_unique seen "Catalogo" podcast.id;
          Some podcast
        end else None
      ) (elements "Catalogo" content)
  | _ -> fail "Radice XML non valida: atteso catalog senza namespace"
)

let encode catalog = protect (fun () ->
  validate_catalog catalog;
  let buffer = Buffer.create 1024 in
  let output = Xmlm.make_output ~decl:true (`Buffer buffer) in
  let emit = Xmlm.output output in
  let start name attributes = emit (`El_start (("", name), attributes)) in
  let finish () = emit `El_end in
  let text_element name value =
    start name [];
    emit (`Data value);
    finish ()
  in
  emit (`Dtd None);
  start "catalog" [];
  List.iter (fun (podcast : podcast) ->
    start "podcast" [( ("", "id"), podcast.id )];
    text_element "title" podcast.title;
    Option.iter (text_element "description") podcast.description;
    List.iter (fun (episode : episode) ->
      start "episode" [( ("", "id"), episode.id )];
      text_element "title" episode.title;
      text_element "duration" (format_duration episode.duration);
      Option.iter (text_element "link") episode.link;
      finish ()
    ) podcast.episodes;
    finish ()
  ) catalog;
  finish ();
  Buffer.contents buffer
)
