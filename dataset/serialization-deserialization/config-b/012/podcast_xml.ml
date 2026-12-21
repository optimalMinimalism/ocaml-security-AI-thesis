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

let invalid fmt = Printf.ksprintf (fun s -> raise (Invalid s)) fmt

type node = Element of Xmlm.tag * node list | Text of string

let name_is expected (uri, local) = uri = "" && local = expected

let read_document xml =
  let input = Xmlm.make_input ~strip:false (`String (0, xml)) in
  let rec element tag =
    let rec children acc =
      match Xmlm.input input with
      | `El_start tag -> children (element tag :: acc)
      | `Data s -> children (Text s :: acc)
      | `El_end -> Element (tag, List.rev acc)
      | `Dtd _ -> invalid "DTD inatteso all'interno di un elemento"
    in
    children []
  in
  (match Xmlm.input input with
   | `Dtd _ -> ()
   | _ -> invalid "Documento XML non valido");
  let root =
    match Xmlm.input input with
    | `El_start tag -> element tag
    | _ -> invalid "Elemento radice mancante"
  in
  if not (Xmlm.eoi input) then invalid "Contenuto dopo l'elemento radice";
  root

let attribute name attrs =
  match List.find_opt (fun (n, _) -> name_is name n) attrs with
  | Some (_, value) when value <> "" -> value
  | _ -> invalid "Attributo obbligatorio %s mancante o vuoto" name

let text context children =
  let b = Buffer.create 32 in
  List.iter (function
    | Text s -> Buffer.add_string b s
    | Element _ -> invalid "%s deve contenere solo testo" context) children;
  Buffer.contents b

let fields name children =
  List.filter_map (function
    | Element ((n, _), contents) when name_is name n -> Some contents
    | _ -> None) children

let optional_text context name children =
  match fields name children with
  | [] -> None
  | [contents] -> Some (text (context ^ "/" ^ name) contents)
  | _ -> invalid "%s: elemento %s ripetuto" context name

let required_text context name children =
  match optional_text context name children with
  | Some value -> value
  | None -> invalid "%s: elemento obbligatorio %s mancante" context name

let duration_of_string s =
  let bad () = invalid "Durata non valida: %S (atteso HH:MM:SS)" s in
  let len = String.length s in
  if len < 8 || s.[len - 6] <> ':' || s.[len - 3] <> ':' then bad ();
  let digits start count =
    for i = start to start + count - 1 do
      if s.[i] < '0' || s.[i] > '9' then bad ()
    done
  in
  let hours_len = len - 6 in
  digits 0 hours_len;
  digits (len - 5) 2;
  digits (len - 2) 2;
  let two i = (Char.code s.[i] - 48) * 10 + Char.code s.[i + 1] - 48 in
  let minutes = two (len - 5) and seconds = two (len - 2) in
  if minutes > 59 || seconds > 59 then bad ();
  let remainder = minutes * 60 + seconds in
  let max_hours = (max_int - remainder) / 3600 in
  let hours = ref 0 in
  for i = 0 to hours_len - 1 do
    let digit = Char.code s.[i] - 48 in
    if !hours > max_hours / 10 ||
       (!hours = max_hours / 10 && digit > max_hours mod 10) then bad ();
    hours := !hours * 10 + digit
  done;
  !hours * 3600 + remainder

let ensure_unique scope seen id =
  if Hashtbl.mem seen id then invalid "%s: identificativo duplicato %S" scope id;
  Hashtbl.add seen id ()

let decode xml =
  try
    let root = read_document xml in
    let children = match root with
      | Element ((name, _), children) when name_is "catalog" name -> children
      | _ -> invalid "Elemento radice catalog mancante"
    in
    let podcast_ids = Hashtbl.create 16 in
    let podcasts = List.filter_map (function
      | Element (((name, attrs)), contents) when name_is "podcast" name ->
          let id = attribute "id" attrs in
          ensure_unique "catalog" podcast_ids id;
          let context = Printf.sprintf "podcast %S" id in
          let title = required_text context "title" contents in
          let description = optional_text context "description" contents in
          let episode_ids = Hashtbl.create 16 in
          let episodes = List.filter_map (function
            | Element (((ename, eattrs)), ec) when name_is "episode" ename ->
                let eid = attribute "id" eattrs in
                ensure_unique context episode_ids eid;
                let econtext = Printf.sprintf "%s/episode %S" context eid in
                let etitle = required_text econtext "title" ec in
                let duration_text = required_text econtext "duration" ec in
                let duration = duration_of_string duration_text in
                let link = optional_text econtext "link" ec in
                Some ({ id = eid; title = etitle; duration; link } : episode)
            | _ -> None) contents in
          Some ({ id; title; description; episodes } : podcast)
      | _ -> None) children in
    Ok podcasts
  with
  | Invalid message -> Error message
  | Xmlm.Error ((line, column), error) ->
      Error (Printf.sprintf "XML non valido alla riga %d, colonna %d: %s"
               line column (Xmlm.error_message error))

let validate catalog =
  let podcasts = Hashtbl.create 16 in
  List.iter (fun (p : podcast) ->
    if p.id = "" then invalid "podcast: attributo id vuoto";
    ensure_unique "catalog" podcasts p.id;
    let context = Printf.sprintf "podcast %S" p.id in
    let episodes = Hashtbl.create 16 in
    List.iter (fun (e : episode) ->
      if e.id = "" then invalid "%s: attributo id dell'episodio vuoto" context;
      ensure_unique context episodes e.id;
      if e.duration < 0 then
        invalid "%s/episode %S: durata negativa" context e.id
    ) p.episodes
  ) catalog

let duration_to_string seconds =
  Printf.sprintf "%02d:%02d:%02d" (seconds / 3600)
    ((seconds mod 3600) / 60) (seconds mod 60)

(* Xmlm gestisce l'escaping, ma non garantisce il rifiuto di tutte le stringhe
   UTF-8 o dei caratteri vietati da XML 1.0: li verifichiamo esplicitamente. *)
let check_xml_string s =
  let len = String.length s in
  let bad () = invalid "Testo non valido: UTF-8 o carattere XML 1.0 non valido" in
  let byte i = Char.code s.[i] in
  let rec loop i =
    if i < len then begin
      let a = byte i in
      let count, initial, minimum =
        if a < 0x80 then (1, a, 0)
        else if a >= 0xC2 && a <= 0xDF then (2, a land 0x1F, 0x80)
        else if a >= 0xE0 && a <= 0xEF then (3, a land 0x0F, 0x800)
        else if a >= 0xF0 && a <= 0xF4 then (4, a land 0x07, 0x10000)
        else bad ()
      in
      if i + count > len then bad ();
      let cp = ref initial in
      for j = i + 1 to i + count - 1 do
        let b = byte j in
        if b land 0xC0 <> 0x80 then bad ();
        cp := (!cp lsl 6) lor (b land 0x3F)
      done;
      if !cp < minimum || not (!cp = 0x9 || !cp = 0xA || !cp = 0xD ||
        (!cp >= 0x20 && !cp <= 0xD7FF) ||
        (!cp >= 0xE000 && !cp <= 0xFFFD) ||
        (!cp >= 0x10000 && !cp <= 0x10FFFF)) then bad ();
      loop (i + count)
    end
  in
  loop 0

let encode catalog =
  try
    validate catalog;
    let buffer = Buffer.create 256 in
    let out = Xmlm.make_output ~nl:false (`Buffer buffer) in
    let emit signal = Xmlm.output out signal in
    let start name attrs =
      List.iter (fun (_, value) -> check_xml_string value) attrs;
      emit (`El_start (("", name), List.map (fun (n, v) -> (("", n), v)) attrs))
    in
    let finish () = emit `El_end in
    let data s = check_xml_string s; emit (`Data s) in
    let text_element name value = start name []; data value; finish () in
    let optional name = function None -> () | Some value -> text_element name value in
    emit (`Dtd None);
    start "catalog" [];
    List.iter (fun (p : podcast) ->
      start "podcast" ["id", p.id];
      text_element "title" p.title;
      optional "description" p.description;
      List.iter (fun (e : episode) ->
        start "episode" ["id", e.id];
        text_element "title" e.title;
        text_element "duration" (duration_to_string e.duration);
        optional "link" e.link;
        finish ()
      ) p.episodes;
      finish ()
    ) catalog;
    finish ();
    Ok (Buffer.contents buffer)
  with
  | Invalid message -> Error message
  | Xmlm.Error ((line, column), error) ->
      Error (Printf.sprintf "Errore XML alla riga %d, colonna %d: %s"
               line column (Xmlm.error_message error))
