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

exception Invalid of string

let fail message = raise (Invalid message)

type node = Element of Xmlm.tag * node list | Text of string

let name_is expected ((namespace, local), _) =
  namespace = "" && local = expected

let rec read_element input tag =
  let rec children acc =
    match Xmlm.input input with
    | `Data text -> children (Text text :: acc)
    | `El_start child ->
        let node = read_element input child in
        children (node :: acc)
    | `El_end -> Element (tag, List.rev acc)
    | `Dtd _ -> fail "DTD inatteso all'interno di un elemento"
  in
  children []

let element_children nodes =
  List.filter_map (function Element (tag, children) -> Some (tag, children) | Text _ -> None) nodes

let matching name nodes =
  List.filter (fun (tag, _) -> name_is name tag) (element_children nodes)

let text_content context nodes =
  let buffer = Buffer.create 32 in
  List.iter (function
    | Text text -> Buffer.add_string buffer text
    | Element _ -> fail (context ^ ": sono consentiti solo contenuti testuali")) nodes;
  Buffer.contents buffer

let optional_text context name nodes =
  match matching name nodes with
  | [] -> None
  | [(_, children)] -> Some (text_content (context ^ "/" ^ name) children)
  | _ -> fail (context ^ ": elemento " ^ name ^ " ripetuto")

let required_text context name nodes =
  match optional_text context name nodes with
  | Some value -> value
  | None -> fail (context ^ ": elemento obbligatorio " ^ name ^ " assente")

let get_id context (_, attributes) =
  match List.assoc_opt ("", "id") attributes with
  | Some id when id <> "" -> id
  | _ -> fail (context ^ ": attributo id obbligatorio assente o vuoto")

let parse_duration context value =
  let invalid () = fail (context ^ ": durata non valida: " ^ value) in
  match String.split_on_char ':' value with
  | [hours; minutes; seconds] ->
      let digits s =
        let rec loop i =
          i = String.length s ||
          (s.[i] >= '0' && s.[i] <= '9' && loop (i + 1))
        in loop 0
      in
      if String.length hours < 2 || String.length minutes <> 2 ||
         String.length seconds <> 2 || not (digits hours && digits minutes && digits seconds)
      then invalid ();
      let m = int_of_string minutes and s = int_of_string seconds in
      if m > 59 || s > 59 then invalid ();
      let h = match int_of_string_opt hours with Some h -> h | None -> invalid () in
      let remainder = m * 60 + s in
      if h > (max_int - remainder) / 3600 then invalid ();
      h * 3600 + remainder
  | _ -> invalid ()

let ensure_unique context ids =
  let seen = Hashtbl.create 16 in
  List.iter (fun id ->
    if id = "" then fail (context ^ ": identificativo vuoto");
    if Hashtbl.mem seen id then fail (context ^ ": identificativo duplicato: " ^ id);
    Hashtbl.add seen id ()) ids

let parse_episode (tag, nodes) =
  let id = get_id "episode" tag in
  let context = "episode " ^ id in
  let title = required_text context "title" nodes in
  let duration = parse_duration context (required_text context "duration" nodes) in
  let link = optional_text context "link" nodes in
  ({ id; title; duration; link } : episode)

let parse_podcast (tag, nodes) =
  let id = get_id "podcast" tag in
  let context = "podcast " ^ id in
  let title = required_text context "title" nodes in
  let description = optional_text context "description" nodes in
  let episodes = List.map parse_episode (matching "episode" nodes) in
  ensure_unique context (List.map (fun (e : episode) -> e.id) episodes);
  ({ id; title; description; episodes } : podcast)

let decode xml =
  try
    let input = Xmlm.make_input ~strip:false (`String (0, xml)) in
    (match Xmlm.input input with `Dtd _ -> () | _ -> fail "Documento XML non valido");
    let root = match Xmlm.input input with
      | `El_start tag -> read_element input tag
      | _ -> fail "Elemento radice catalog assente"
    in
    if not (Xmlm.eoi input) then fail "Contenuto dopo la radice catalog";
    match root with
    | Element (tag, nodes) when name_is "catalog" tag ->
        let podcasts = List.map parse_podcast (matching "podcast" nodes) in
        ensure_unique "catalog" (List.map (fun (p : podcast) -> p.id) podcasts);
        Ok podcasts
    | _ -> Error "La radice deve essere catalog"
  with
  | Invalid message -> Error message
  | Xmlm.Error ((line, column), error) ->
      Error (Printf.sprintf "XML non valido alla riga %d, colonna %d: %s" line column (Xmlm.error_message error))
  | End_of_file -> Error "Documento XML incompleto"

let validate catalog =
  ensure_unique "catalog" (List.map (fun (p : podcast) -> p.id) catalog);
  List.iter (fun (p : podcast) ->
    ensure_unique ("podcast " ^ p.id) (List.map (fun (e : episode) -> e.id) p.episodes);
    List.iter (fun (e : episode) ->
      if e.duration < 0 then fail ("episode " ^ e.id ^ ": durata negativa")) p.episodes) catalog

(* Xmlm expects valid UTF-8 and XML character data. Validate it through its
   parser after writing, so invalid input is returned as an error. *)
let encode catalog =
  try
    validate catalog;
    let buffer = Buffer.create 256 in
    let output = Xmlm.make_output ~nl:false (`Buffer buffer) in
    let start name attrs = Xmlm.output output (`El_start (("", name), attrs)) in
    let finish () = Xmlm.output output `El_end in
    let text_element name value =
      start name [];
      Xmlm.output output (`Data value);
      finish ()
    in
    let id_attr id = [(("", "id"), id)] in
    Xmlm.output output (`Dtd None);
    start "catalog" [];
    List.iter (fun (p : podcast) ->
      start "podcast" (id_attr p.id);
      text_element "title" p.title;
      Option.iter (text_element "description") p.description;
      List.iter (fun (e : episode) ->
        start "episode" (id_attr e.id);
        text_element "title" e.title;
        let h = e.duration / 3600 in
        let m = (e.duration mod 3600) / 60 in
        let s = e.duration mod 60 in
        text_element "duration" (Printf.sprintf "%02d:%02d:%02d" h m s);
        Option.iter (text_element "link") e.link;
        finish ()) p.episodes;
      finish ()) catalog;
    finish ();
    let xml = Buffer.contents buffer in
    (match decode xml with Ok _ -> Ok xml | Error message -> Error ("Dati XML non validi: " ^ message))
  with
  | Invalid message -> Error message
  | Xmlm.Error ((line, column), error) ->
      Error (Printf.sprintf "XML non valido alla riga %d, colonna %d: %s" line column (Xmlm.error_message error))
  | Invalid_argument message -> Error ("Dati non validi: " ^ message)
